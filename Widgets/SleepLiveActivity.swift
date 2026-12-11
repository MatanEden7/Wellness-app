import ActivityKit
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices

struct SleepLiveActivity: Widget {
    let kind = "SleepLiveActivity"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepActivityAttributes.self) { context in
            SleepActivityFamilyView(state: context.state, attributes: context.attributes)
                .widgetURL(WellnessDeepLink.sleep.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Sleep", systemImage: "moon.zzz.fill")
                        .font(.caption)
                        .foregroundStyle(.purple)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                        .font(.caption.bold().monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text("Sleeping since \(context.attributes.startedAt.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            } compactLeading: {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(.purple)
            } compactTrailing: {
                Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                    .monospacedDigit()
                    .frame(width: 50)
            } minimal: {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(.purple)
            }
            .widgetURL(WellnessDeepLink.sleep.url)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

/// Lock screen (`.medium`) or the Apple Watch Smart Stack (`.small`).
struct SleepActivityFamilyView: View {
    @Environment(\.activityFamily) private var family
    let state: SleepActivityAttributes.ContentState
    let attributes: SleepActivityAttributes

    var body: some View {
        switch family {
        case .small:
            VStack(alignment: .leading, spacing: 2) {
                Label("Sleep", systemImage: "moon.zzz.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.purple)
                Text(timerInterval: attributes.startedAt...Date.distantFuture, countsDown: false)
                    .font(.title2.bold().monospacedDigit())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        default:
            SleepLiveActivityView(state: state, attributes: attributes)
                .padding()
        }
    }
}

struct SleepLiveActivityView: View {
    let state: SleepActivityAttributes.ContentState
    let attributes: SleepActivityAttributes

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label("Sleep Tracking", systemImage: "moon.zzz.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.purple)
                Text("Since \(attributes.startedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(timerInterval: attributes.startedAt...Date.distantFuture, countsDown: false)
                .font(.title2.bold().monospacedDigit())
        }
    }
}
