import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices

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

private enum FastStyle {
    static let accent = Color.orange
}

private func fastRange(_ context: ActivityViewContext<FastingActivityAttributes>) -> ClosedRange<Date> {
    FastActivityPhase.ring(start: context.attributes.startedAt, targetEnd: context.state.targetEnd)
}

/// Stale at the goal (`LiveActivityLifecycle.fastStaleDate`): the system redraws it then.
private func goalReached(_ context: ActivityViewContext<FastingActivityAttributes>) -> Bool {
    FastActivityPhase.phase(targetEnd: context.state.targetEnd, isStale: context.isStale, now: .now) == .goalReached
}

/// "Fasting", or "Goal reached" with a tick once the goal is passed.
private struct FastTitle: View {
    let reached: Bool

    var body: some View {
        if reached {
            Label("Goal reached", systemImage: "checkmark.circle.fill")
        } else {
            Text("Fasting")
        }
    }
}

/// The ring to the goal, filled by the system as time passes (full past the goal).
private struct FastRing: View {
    let range: ClosedRange<Date>
    let size: CGFloat
    var icon = true

    var body: some View {
        ProgressView(timerInterval: range, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            if icon { Image(systemName: "timer").font(.system(size: size * 0.4, weight: .bold)) }
        }
        .progressViewStyle(.circular)
        .tint(FastStyle.accent)
        .frame(width: size, height: size)
    }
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

/// Lock Screen (`.medium`) or the Apple Watch Smart Stack (`.small`). Leading
/// alignment throughout, so it mirrors in Hebrew.
struct FastingActivityFamilyView: View {
    @Environment(\.activityFamily) private var family
    @Environment(\.locale) private var locale
    let context: ActivityViewContext<FastingActivityAttributes>

    private var start: Date { context.attributes.startedAt }

    /// "צום מ־08:00, היעד ב־00:00": times, so the label never goes stale.
    private var spoken: Text {
        Text(WidgetSpeech.fasting(since: start, goalAt: context.state.targetEnd, locale: locale))
    }

    var body: some View {
        switch family {
        case .small:
            HStack(spacing: 8) {
                FastRing(range: fastRange(context), size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    FastTitle(reached: goalReached(context)).font(.caption2.bold()).foregroundStyle(FastStyle.accent)
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .font(.title3.bold().monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("Goal \(context.state.targetEnd.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        default:
            HStack(spacing: 14) {
                FastRing(range: fastRange(context), size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    FastTitle(reached: goalReached(context)).font(.subheadline.bold()).foregroundStyle(FastStyle.accent)
                    Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        .font(.title.bold().monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("\(context.state.targetMinutes / 60) h goal · ends \(context.state.targetEnd.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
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
            .padding()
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
