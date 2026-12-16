import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessExtensionUI

// The running fast on the Lock Screen, in the Dynamic Island and on the Watch's Smart
// Stack (Pro F5, §25): time fasted counting live, a ring to the goal, the goal's time,
// and "Stop fast" (`StopFastIntent`, runs in the app without opening it). Started and
// ended by `LiveActivityCoordinator` / the fast intents only while fasting is unlocked.

struct FastingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FastingActivityAttributes.self) { context in
            FastingActivityFamilyView(context: context)
                .activityBackgroundTint(Color(.systemBackground).opacity(0.6))
                .widgetURL(WellnessDeepLink.dashboard.url)
        } dynamicIsland: { context in
            let range = fastRange(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FastRing(range: range, size: 44)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        FastTitle(reached: goalReached(context)).font(.caption).foregroundStyle(.secondary)
                        Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                            .font(.title2.bold().monospacedDigit())
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Goal").font(.caption).foregroundStyle(.secondary)
                        Text(context.state.targetEnd, style: .time).font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    StopFastButton()
                }
            } compactLeading: {
                FastRing(range: range, size: 20, icon: false)
            } compactTrailing: {
                Text(timerInterval: context.attributes.startedAt...Date.distantFuture, countsDown: false)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: 56)
                    .foregroundStyle(FastStyle.accent)
            } minimal: {
                FastRing(range: range, size: 20, icon: false)
            }
            .keylineTint(FastStyle.accent)
            .widgetURL(WellnessDeepLink.dashboard.url)
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

private func fastRange(_ context: ActivityViewContext<FastingActivityAttributes>) -> ClosedRange<Date> {
    FastActivityPhase.ring(start: context.attributes.startedAt, targetEnd: context.state.targetEnd)
}

/// Stale at the goal (`LiveActivityLifecycle.fastStaleDate`): the system redraws it then.
private func goalReached(_ context: ActivityViewContext<FastingActivityAttributes>) -> Bool {
    FastActivityPhase.phase(targetEnd: context.state.targetEnd, isStale: context.isStale, now: .now) == .goalReached
}

private struct StopFastButton: View {
    var body: some View {
        Button(intent: StopFastIntent()) {
            Label("Stop fast", systemImage: "stop.fill")
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(FastStyle.accent)
    }
}

/// Lock Screen (`.medium`) or the Apple Watch Smart Stack (`.small`): the layout is
/// `FastingActivityLayout` (WellnessExtensionUI, tested there) with "Stop fast" passed in.
struct FastingActivityFamilyView: View {
    @Environment(\.activityFamily) private var family
    let context: ActivityViewContext<FastingActivityAttributes>

    var body: some View {
        FastingActivityLayout(
            start: context.attributes.startedAt, targetMinutes: context.state.targetMinutes,
            targetEnd: context.state.targetEnd, isStale: context.isStale, small: family == .small
        ) {
            Button(intent: StopFastIntent()) {
                Image(systemName: "stop.fill")
                    .font(.body.bold())
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .tint(FastStyle.accent)
            .accessibilityLabel(Text("Stop fast"))
        }
    }
}

#Preview("Fasting · Lock Screen", as: .content, using: FastingActivityAttributes(startedAt: WidgetSnapshot.sampleNow)) {
    FastingLiveActivity()
} contentStates: {
    FastingActivityAttributes.ContentState(targetMinutes: 16 * 60,
                                           targetEnd: WidgetSnapshot.sampleNow.addingTimeInterval(16 * 3600))
}

#Preview("Fasting · expanded", as: .dynamicIsland(.expanded),
         using: FastingActivityAttributes(startedAt: WidgetSnapshot.sampleNow)) {
    FastingLiveActivity()
} contentStates: {
    FastingActivityAttributes.ContentState(targetMinutes: 16 * 60,
                                           targetEnd: WidgetSnapshot.sampleNow.addingTimeInterval(16 * 3600))
}
