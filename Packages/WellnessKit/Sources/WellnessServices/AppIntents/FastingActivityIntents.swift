#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import AppIntents
import Foundation
import WidgetKit

// Start / stop a fast from the Home Screen widget, the Control Center control and the
// fasting Live Activity (Pro F5, §25). They are Live Activity intents, so they run in
// the app's process: the tap is queued like every widget tap (`WidgetActionQueue`, the
// app writes it into the store when next active) and the Live Activity starts or ends
// at once, without opening the app.

@MainActor
enum FastingActivityRefresh {
    static func afterTap() async {
        await LiveActivityController.shared.syncFast(LiveActivityPlanner.fastingSummary(snapshotAt: .now))
        WidgetReloader.reload(after: .stopFast)   // start or stop: the fasting widgets and control
    }
}

/// "Stop fast" on the Live Activity: stops whatever fast runs.
public struct StopFastIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Stop fast"
    public static let isDiscoverable = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        // The activity only exists while fasting is unlocked, so it needs no Home editor.
        WidgetIntentHandler.setFast(running: false, at: .now, enabled: true)
        await FastingActivityRefresh.afterTap()
        return .result()
    }
}

/// The widget's start / stop button.
public struct ToggleFastActivityIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start or stop the fast"
    public static let isDiscoverable = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.toggleFast(at: .now) { await FastingActivityRefresh.afterTap() }
        return .result()
    }
}

/// The Control Center switch: on while a fast runs.
public struct SetFastActivityIntent: SetValueIntent, LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start or stop the fast"
    public static let isDiscoverable = false

    @Parameter(title: "Fasting")
    public var value: Bool

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.setFast(running: value, at: .now) { await FastingActivityRefresh.afterTap() }
        return .result()
    }
}
#endif
