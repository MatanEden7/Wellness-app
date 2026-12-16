import ActivityKit
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessExtensionUI

struct SleepLiveActivity: Widget {
    let kind = "SleepLiveActivity"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepActivityAttributes.self) { context in
            SleepActivityFamilyView(state: context.state, attributes: context.attributes)
                .widgetURL(WellnessDeepLink.sleep.url)
        } dynamicIsland: { context in
            let start = context.attributes.startedAt
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SleepTitle().font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandCompactTimer(range: start...Date.distantFuture, countsDown: false, maxWidth: 90)
                        .font(.caption.bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    SleepIslandBottom(start: start)
                }
            } compactLeading: {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(.purple)
            } compactTrailing: {
                IslandCompactTimer(range: start...Date.distantFuture, countsDown: false, maxWidth: 50)
            } minimal: {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(.purple)
            }
            .widgetURL(WellnessDeepLink.sleep.url)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

/// Lock screen (`.medium`) or the Apple Watch Smart Stack (`.small`): the layout is
/// `SleepActivityLayout` (WellnessExtensionUI, tested there).
struct SleepActivityFamilyView: View {
    @Environment(\.activityFamily) private var family
    @Environment(\.locale) private var locale
    let state: SleepActivityAttributes.ContentState
    let attributes: SleepActivityAttributes

    var body: some View {
        SleepActivityLayout(start: attributes.startedAt, small: family == .small)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(WidgetSpeech.sleeping(since: attributes.startedAt, locale: locale)))
    }
}
