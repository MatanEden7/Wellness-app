import AppIntents
import SwiftUI
import WidgetKit
import WellnessServices

// Controls for Control Center, the Lock Screen and the Action button (iOS 18, §25).
// They can't be hidden at run time (a widget bundle takes `if` only for #available), so
// one build setting on the extension compiles them in: WELLNESS_WIDGET_CONTROLS = YES
// turns on the conditions in WELLNESS_CONTROL_CONDITIONS_YES (`WELLNESS_CONTROLS`, and
// `WELLNESS_FAST_CONTROL` for the fast one). A test keeps the project's default in step
// with `WidgetControlsGate` (`ReleaseScope.showsWidgetControls`). Taps go through the
// same queue as the widget buttons (`WidgetActionQueue`).

/// "+1 glass of water": works from the Lock Screen without unlocking.
struct WaterControl: ControlWidget {
    static let kind = "Control.water"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: WaterControlValue()) { glasses in
            ControlWidgetButton(action: AddWaterGlassIntent()) {
                Label {
                    Text("+1 glass of water")
                    if let glasses { Text("\(glasses.count) of \(glasses.goal)") }
                } icon: {
                    Image(systemName: "drop.fill")
                }
            }
        }
        .displayName("+1 glass of water")
        .description("Adds a glass of water to today without opening the app.")
    }
}

struct WaterControlValue: ControlValueProvider {
    struct Glasses: Sendable { var count: Int; var goal: Int }

    var previewValue: Glasses? { Glasses(count: 3, goal: 8) }

    func currentValue() async throws -> Glasses? {
        guard let s = WidgetSnapshotStore.loadResolved(at: .now), s.showsWater,
              let count = s.waterGlasses, let goal = s.waterGoal else { return nil }
        return Glasses(count: count, goal: goal)
    }
}

/// "Log a meal": opens the app on a new meal.
struct LogMealControl: ControlWidget {
    static let kind = "Control.logMeal"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: LogMealIntent()) {
                Label("Log a meal", systemImage: "fork.knife")
            }
        }
        .displayName("Log a meal")
        .description("Opens the app on a new meal.")
    }
}

/// "Start / stop fast": a switch that is on while a fast runs (Pro F5).
struct FastControl: ControlWidget {
    static let kind = "Control.fast"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: FastControlValue()) { running in
            ControlWidgetToggle(isOn: running, action: SetFastActivityIntent()) {
                Label("Fast", systemImage: "timer")
            } valueLabel: { isOn in
                Text(isOn ? "Fasting" : "Not fasting")
            }
        }
        .displayName("Start or stop fast")
        .description("Starts a fast with your last plan, or ends the one running.")
    }
}

struct FastControlValue: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        WidgetSnapshotStore.loadResolved(at: .now)?.fasting?.active != nil
    }
}

/// Parked: the control now uses `SetFastActivityIntent` (WellnessServices), which also
/// starts / ends the fasting Live Activity.
struct SetFastIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Start or stop the fast"
    static let isDiscoverable = false

    @Parameter(title: "Fasting")
    var value: Bool

    init() {}

    func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.setFast(running: value, at: .now) {
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
        return .result()
    }
}
