import AppIntents
import SwiftUI
import WidgetKit
import WellnessServices

// Interactive widget buttons (§25 H6, free, `ReleaseScope.showsHomeEditor`).
// The intents run in this extension: they only queue the tap in the app group
// (`WidgetIntentHandler`); the widgets show it at once and the app writes it into
// its stores when it is next active (`WidgetActionInbox`).

struct AddWaterGlassIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a glass of water"
    static let isDiscoverable = false
    /// From the Lock Screen control without unlocking: it only adds a glass.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    init() {}

    func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.addWater(at: .now) {
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
        return .result()
    }
}

struct MarkEventDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark as done"
    static let isDiscoverable = false

    /// `WidgetEvent.id`: "eventId|yyyy-MM-dd".
    @Parameter(title: "Event")
    var eventKey: String

    init() {}

    init(eventKey: String) {
        self.eventKey = eventKey
    }

    func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.markDone(widgetEventId: eventKey, at: .now) {
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}

/// "+1 glass" — a small capsule button.
struct AddWaterButton: View {
    var body: some View {
        Button(intent: AddWaterGlassIntent()) {
            Label("+1 glass", systemImage: "drop.fill")
                .font(.caption2.bold())
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.cyan)
        .accessibilityLabel(Text("Add a glass of water"))
    }
}

/// "Weigh in" — opens the app's weigh-in sheet. A link, so only in medium and
/// larger widgets (a small widget is one tap target).
struct WeighInLink: View {
    var body: some View {
        Link(destination: WellnessDeepLink.weighIn.url) {
            Label("Weigh in", systemImage: "scalemass")
                .font(.caption2.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.purple.opacity(0.15), in: Capsule())
                .foregroundStyle(.purple)
        }
    }
}

/// "Mark done" for the next scheduled item.
struct MarkDoneButton: View {
    let eventKey: String
    let title: String

    var body: some View {
        Button(intent: MarkEventDoneIntent(eventKey: eventKey)) {
            Image(systemName: "checkmark.circle")
                .font(.body)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.green)
        .accessibilityLabel(Text("Mark \(title) as done"))
    }
}
