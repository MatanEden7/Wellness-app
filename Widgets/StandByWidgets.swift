import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessExtensionUI
import WellnessWidgetsUI

// StandBy (§25): the iPhone on its side, charging, shows small widgets scaled up with
// their background removed; at night it tints them red (`widgetRenderingMode` vibrant).
// There the in-app card layout reads small, so the small Home widgets switch to one big
// numeral, and a "Today" widget sums up calories, water, the fast and the next workout.


// The layouts (StandByReadingView, StandByBar, TodayStandByView) live in
// WellnessExtensionUI, where the tests draw them.

extension StandByReadingView {
    init(kind: HomeScreenWidgetKind, reading: HomeWidgetReading, stale: Bool = false) {
        self.init(title: Text(kind.galleryName), icon: kind.icon, accent: kind.accent, reading: reading, stale: stale)
    }
}

// MARK: - "Today" widget

struct TodayStandByWidget: Widget {
    static let kind = "Home.todayStandBy"
    var allFamilies = false

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FavoriteMealsProvider()) { entry in
            TodayStandByWidgetView(snapshot: entry.snapshot, now: entry.date)
                .widgetURL(WellnessDeepLink.dashboard.url)
                .widgetTypeCap()
                .containerBackground(for: .widget) { HomeWidgetBackground() }
        }
        .configurationDisplayName("Today at a glance")
        .description("Calories, water, your fast and the next workout — made for StandBy.")
        .supportedFamilies(allFamilies ? [.systemSmall, .systemMedium] : galleryFamilies(Self.kind))
    }
}

/// Adds the family and the Pro state to the shared layout.
struct TodayStandByWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: WidgetSnapshot?
    let now: Date

    var body: some View {
        TodayStandByView(snapshot: snapshot, now: now, medium: family == .systemMedium,
                         fastingUnlocked: HomeScreenWidgetGate.unlocked(.fasting, unlocked: WidgetProState.load()))
    }
}

#Preview("Today · small", as: .systemSmall) {
    TodayStandByWidget(allFamilies: true)
} timeline: { FavoriteMealsEntry(date: .now, snapshot: .sample) }

#Preview("Today · medium", as: .systemMedium) {
    TodayStandByWidget(allFamilies: true)
} timeline: { FavoriteMealsEntry(date: .now, snapshot: .sample) }
