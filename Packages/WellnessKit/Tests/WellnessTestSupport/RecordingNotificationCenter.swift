#if canImport(UserNotifications)
import Foundation
@preconcurrency import UserNotifications
import WellnessServices

/// What one `add` call carried, flattened to plain values so a test can compare it.
public struct RecordedNotification: Sendable, Equatable {
    public let identifier: String
    public let title: String
    public let body: String
    public let category: String
    /// `content.sound != nil`
    public let hasSound: Bool
    public let userInfo: [String: String]
    /// Set for a calendar trigger: the components the system would match.
    public let triggerComponents: DateComponents?
    /// Set for a time-interval trigger (snooze).
    public let triggerInterval: TimeInterval?
    /// No trigger at all: the system shows it immediately.
    public var isImmediate: Bool { triggerComponents == nil && triggerInterval == nil }
}

/// A `NotificationCenterClient` that keeps the pending requests in memory.
/// Add, remove and list behave like the system's (adding an identifier that is
/// already pending replaces it), and `failOnAdd` makes chosen requests throw.
/// Lock-protected so it can be called from any actor.
public final class RecordingNotificationCenter: NotificationCenterClient, @unchecked Sendable {
    public struct AddFailure: Error, Equatable { public init() {} }

    private let lock = NSLock()
    private var pending: [RecordedNotification] = []
    private var added: [String] = []
    private var removedIds: [[String]] = []
    private var removeAllCount = 0
    private var registered: Set<UNNotificationCategory> = []
    private var authorizationOptions: [UNAuthorizationOptions] = []
    private var failIf: (@Sendable (String) -> Bool)?

    public init() {}

    // MARK: - What the tests read

    /// Requests currently pending, in the order they were first added.
    public var requests: [RecordedNotification] { lock.withLock { pending } }
    public var identifiers: [String] { requests.map(\.identifier) }
    public func request(_ identifier: String) -> RecordedNotification? {
        requests.first { $0.identifier == identifier }
    }

    /// Every identifier ever passed to a successful `add`, including ones later removed.
    public var everAdded: [String] { lock.withLock { added } }
    /// Each `removePendingRequests` call's identifiers, in order.
    public var removals: [[String]] { lock.withLock { removedIds } }
    public var removeAllCalls: Int { lock.withLock { removeAllCount } }
    public var categories: Set<UNNotificationCategory> { lock.withLock { registered } }
    public var requestedAuthorization: [UNAuthorizationOptions] { lock.withLock { authorizationOptions } }
    /// What `requestAuthorization` answers.
    public var authorizationResult = true

    // MARK: - What the tests control

    /// `add` throws `AddFailure` for any request whose identifier satisfies `predicate`.
    public func failOnAdd(where predicate: (@Sendable (String) -> Bool)?) {
        lock.withLock { failIf = predicate }
    }

    /// Puts a request in the pending list without going through the scheduler, for a test
    /// that needs something the pipeline did not write (a snooze, `rest_end`, a legacy id).
    public func seed(_ identifier: String, title: String = "", body: String = "", category: String = "") {
        lock.withLock {
            pending.append(RecordedNotification(
                identifier: identifier, title: title, body: body, category: category,
                hasSound: false, userInfo: [:], triggerComponents: nil, triggerInterval: nil))
        }
    }

    // MARK: - NotificationCenterClient

    public func add(_ request: UNNotificationRequest) async throws {
        let recorded = Self.record(request)
        try lock.withLock {
            if let failIf, failIf(request.identifier) { throw AddFailure() }
            pending.removeAll { $0.identifier == recorded.identifier }
            pending.append(recorded)
            added.append(recorded.identifier)
        }
    }

    public func pendingRequestIdentifiers() async -> [String] { identifiers }

    public func removePendingRequests(withIdentifiers ids: [String]) {
        lock.withLock {
            removedIds.append(ids)
            pending.removeAll { ids.contains($0.identifier) }
        }
    }

    public func removeAllPendingRequests() {
        lock.withLock {
            removeAllCount += 1
            pending.removeAll()
        }
    }

    public func setCategories(_ categories: Set<UNNotificationCategory>) {
        lock.withLock { registered = categories }
    }

    public func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        lock.withLock { authorizationOptions.append(options) }
        return authorizationResult
    }

    // MARK: -

    private static func record(_ request: UNNotificationRequest) -> RecordedNotification {
        let content = request.content
        var info: [String: String] = [:]
        for (key, value) in content.userInfo {
            if let key = key as? String, let value = value as? String { info[key] = value }
        }
        let calendarTrigger = request.trigger as? UNCalendarNotificationTrigger
        let intervalTrigger = request.trigger as? UNTimeIntervalNotificationTrigger
        return RecordedNotification(
            identifier: request.identifier, title: content.title, body: content.body,
            category: content.categoryIdentifier, hasSound: content.sound != nil,
            userInfo: info, triggerComponents: calendarTrigger?.dateComponents,
            triggerInterval: intervalTrigger?.timeInterval)
    }
}
#endif
