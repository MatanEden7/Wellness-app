import Foundation
import Observation
import os
import WellnessDomain
import WellnessModels
import WellnessPersistence
import WellnessServices

/// Posts and withdraws the "fast complete" notification. The app's one is
/// `FastingEndNotifier`; tests pass a recording one.
public protocol FastingEndNotifying: Sendable {
    func schedule(_ session: FastingSession) async
    func cancel() async
}

/// The production notifier: one `fasting_end` request at the fast's target end,
/// with the user's sound setting, skipped inside Shabbat mode's window. The copy
/// comes from the caller (the UI layer owns the string catalog).
public struct FastingEndNotifier: FastingEndNotifying {
    private let scheduler: NotificationScheduler
    private let prefs: NotificationPreferencesStore
    private let copy: @Sendable (_ hours: Int) -> (title: String, body: String)
    private let now: @Sendable () -> Date
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "fasting")

    public init(
        scheduler: NotificationScheduler = NotificationScheduler(),
        prefs: NotificationPreferencesStore = NotificationPreferencesStore(),
        now: @escaping @Sendable () -> Date = { Date() },
        copy: @escaping @Sendable (_ hours: Int) -> (title: String, body: String)
    ) {
        self.scheduler = scheduler
        self.prefs = prefs
        self.now = now
        self.copy = copy
    }

    public func schedule(_ session: FastingSession) async {
        let p = prefs.load()
        let text = copy(session.targetMinutes / 60)
        do {
            try await scheduler.scheduleFastingEnd(
                at: session.targetEnd, title: text.title, body: text.body,
                soundEnabled: p.soundEnabled,
                quietWindow: p.shabbatModeEnabled ? p.shabbatWindow : nil, now: now())
        } catch {
            Self.log.error("fasting schedule failed: \(String(describing: error), privacy: .public)")
        }
    }

    public func cancel() async { scheduler.cancelFastingEnd() }
}

/// Intermittent fasting (Pro, `ReleaseScope.proFasting`, F5): start a fast from a
/// preset, watch it, stop it, and keep the history. At most one fast runs at a time.
/// The preset and custom hours chosen last are remembered in `Preferences`.
@MainActor @Observable
public final class FastingFeatureStore {
    /// The running fast, if any.
    public private(set) var active: FastingSession?
    /// Finished fasts, newest first.
    public private(set) var history: [FastingSession] = []
    public private(set) var summary: FastingSummary = .empty
    /// True after a failed load/save; the screen shows an alert and resets it.
    public var didFail = false

    private let store: any FastingStore
    private let prefs: Preferences
    private let notifier: (any FastingEndNotifying)?
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "fasting")

    /// How far back a fast's start may be set ("I started two hours ago").
    public static let maxBackdate: TimeInterval = 24 * 3600

    public init(
        store: any FastingStore, prefs: Preferences = Preferences(),
        notifier: (any FastingEndNotifying)? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .wellnessGregorian
    ) {
        self.store = store
        self.prefs = prefs
        self.notifier = notifier
        self.now = now
        self.calendar = calendar
    }

    public var preset: FastingPreset { prefs.fastingPreset }
    public var customHours: Int { prefs.fastingCustomHours }

    public func load() async {
        do {
            let all = try await store.allFastingSessions()
            // Two running fasts can only come from two devices syncing: the newest wins.
            active = all.filter(\.isActive).max { $0.startedAt < $1.startedAt }
            history = FastingHistory.finished(all)
            summary = FastingSummary.build(all, now: now(), calendar: calendar)
        } catch {
            Self.log.error("load fasting failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    /// Starts a fast; `startedAt` lets the user say it began earlier (up to a day
    /// back, never in the future). Refused while one is running.
    @discardableResult
    public func start(preset: FastingPreset, customHours: Int? = nil, startedAt: Date? = nil) async -> Bool {
        await load()
        guard active == nil else { return false }
        let t = now()
        let start = min(max(startedAt ?? t, t.addingTimeInterval(-Self.maxBackdate)), t)
        prefs.fastingPreset = preset
        if let customHours { prefs.fastingCustomHours = customHours }
        let session = FastingSession(
            startedAt: start, targetMinutes: preset.targetMinutes(customHours: prefs.fastingCustomHours),
            preset: preset, updatedAt: t)
        guard await save(session) else { return false }
        await notifier?.schedule(session)
        return true
    }

    /// Ends the running fast now, reached or not. `endedAt` lets a tap made earlier
    /// (a widget button, §25) end it at the moment of the tap; never in the future.
    @discardableResult
    public func stop(endedAt: Date? = nil) async -> Bool {
        await load()
        guard var session = active else { return false }
        let t = now()
        session.endedAt = max(min(endedAt ?? t, t), session.startedAt)
        session.updatedAt = t
        guard await save(session) else { return false }
        await notifier?.cancel()
        return true
    }

    /// Removes a fast from the history; removing the running one discards it.
    @discardableResult
    public func delete(id: String) async -> Bool {
        do {
            let wasActive = active?.id == id
            try await store.deleteFastingSession(id: id)
            if wasActive { await notifier?.cancel() }
            await load()
            return true
        } catch {
            Self.log.error("delete fast failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
    }

    /// Re-posts the running fast's end notification (after a launch, a restore or a
    /// change to Shabbat mode / sound), or withdraws it when nothing runs.
    public func refreshNotification() async {
        await load()
        if let active, !active.reachedTarget(at: now()) {
            await notifier?.schedule(active)
        } else {
            await notifier?.cancel()
        }
    }

    private func save(_ session: FastingSession) async -> Bool {
        do {
            try await store.saveFastingSession(session)
            await load()
            return true
        } catch {
            Self.log.error("save fast failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
    }
}
