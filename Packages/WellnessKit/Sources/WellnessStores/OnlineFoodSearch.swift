import Foundation
import Observation
import WellnessServices

/// The "search more products online" step of the food picker (Roadmap L10).
///
/// Local search always comes first and stays separate: nothing goes online until
/// the user taps the button (`start`). After that, editing the text searches
/// again after a short pause (`textChanged`), cancelling the call in flight.
/// Answers are kept in memory for the recent queries, so going back and forth
/// between two spellings asks once each. Offline answers are not kept.
@MainActor @Observable
public final class OnlineFoodSearch {
    public enum State: Equatable, Sendable {
        /// Not searching online (the picker shows the "search online" offer).
        case idle
        case loading(query: String)
        case results(query: String, [OnlineFoodProduct])
        case noResults(query: String)
        case offline(query: String)
        /// Connected but no answer (timeout, busy server, rate limit): try again soon.
        case unavailable(query: String)
    }

    public private(set) var state: State = .idle
    public var isActive: Bool { state != .idle }

    /// Recent queries kept in memory.
    public static let cacheLimit = 20
    /// Long enough that typing a word sends one request, not one a letter (Open Food
    /// Facts allows 10 searches a minute).
    public static let defaultDebounce: Duration = .milliseconds(600)

    /// Products the user already has (by barcode, or name + brand) are dropped from
    /// the online results; `MealFeatureStore` sets it to its food list. Applied when
    /// results are shown, so a cached answer reflects foods saved since.
    @ObservationIgnored public var isKnown: (@MainActor (OnlineFoodProduct) -> Bool)?

    @ObservationIgnored private let searcher: any OnlineFoodSearching
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let pause: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private var cache: [String: OnlineFoodSearchResult] = [:]
    @ObservationIgnored private var cacheOrder: [String] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var currentKey: String?

    /// `pause` waits out the debounce (`Task.sleep` in the app; tests pass one
    /// that returns at once or waits on a signal).
    public init(
        searcher: any OnlineFoodSearching,
        debounce: Duration = OnlineFoodSearch.defaultDebounce,
        pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.searcher = searcher
        self.debounce = debounce
        self.pause = pause
    }

    /// True when `text` is worth sending (at least two letters or digits).
    public static func canSearch(_ text: String) -> Bool {
        FoodSearchText.cacheKey(text) != nil
    }

    /// The user tapped "search online": search now, no pause.
    public func start(_ text: String) {
        run(text, debounced: false)
    }

    /// The search field changed. Does nothing until the user has started an online
    /// search; then searches again after a pause, or stops when the text is too short.
    public func textChanged(_ text: String) {
        guard isActive else { return }
        guard let key = FoodSearchText.cacheKey(text) else {
            reset()
            return
        }
        guard key != currentKey else { return }
        run(text, debounced: true)
    }

    /// Back to the offer; the call in flight is cancelled. The cache stays.
    public func reset() {
        task?.cancel()
        task = nil
        currentKey = nil
        state = .idle
    }

    /// Tests: wait until the current search (if any) has finished.
    public func settle() async {
        await task?.value
    }

    private func run(_ text: String, debounced: Bool) {
        task?.cancel()
        task = nil
        guard let key = FoodSearchText.cacheKey(text), let query = FoodSearchText.normalized(text) else {
            reset()
            return
        }
        currentKey = key
        if let cached = cache[key] {
            apply(cached, query: query)
            return
        }
        state = .loading(query: query)
        let searcher = searcher, pause = pause, debounce = debounce
        task = Task { [weak self] in
            if debounced {
                do { try await pause(debounce) } catch { return }
            }
            guard !Task.isCancelled else { return }
            let result = await searcher.search(query)
            guard !Task.isCancelled, let self, self.currentKey == key else { return }
            self.remember(result, key: key)
            self.apply(result, query: query)
        }
    }

    private func apply(_ result: OnlineFoodSearchResult, query: String) {
        switch result {
        case .found(let products):
            let fresh = isKnown.map { known in products.filter { !known($0) } } ?? products
            state = fresh.isEmpty ? .noResults(query: query) : .results(query: query, fresh)
        case .noResults: state = .noResults(query: query)
        case .offline: state = .offline(query: query)
        case .unavailable: state = .unavailable(query: query)
        }
    }

    private func remember(_ result: OnlineFoodSearchResult, key: String) {
        // Only real answers are kept: offline / unavailable try again next time.
        guard result != .offline, result != .unavailable else { return }
        if cache[key] == nil { cacheOrder.append(key) }
        cache[key] = result
        while cacheOrder.count > Self.cacheLimit {
            cache[cacheOrder.removeFirst()] = nil
        }
    }
}
