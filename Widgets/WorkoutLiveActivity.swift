import ActivityKit
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices

struct WorkoutLiveActivity: Widget {
    let kind = "WorkoutLiveActivity"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutActivityFamilyView(state: context.state, attributes: context.attributes)
                .widgetURL(WellnessDeepLink.workouts.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    WorkoutTitleLabel(templateName: context.attributes.templateName)
                        .font(.caption)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Set \(context.state.currentSet)/\(context.state.totalSets)")
                        .font(.caption.bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let restEnd = context.state.restEndDate {
                        HStack {
                            Image(systemName: "timer")
                            RestCountdown(end: restEnd)
                                .font(.title2.bold().monospacedDigit())
                            Spacer()
                            Text(context.state.exerciseName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack {
                            Text(context.state.exerciseName)
                                .font(.headline)
                            Spacer()
                            Text("Working")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell")
                    .foregroundStyle(.blue)
            } compactTrailing: {
                if let restEnd = context.state.restEndDate {
                    RestCountdown(end: restEnd)
                        .monospacedDigit()
                        .frame(width: 40)
                } else {
                    Text("\(context.state.currentSet)/\(context.state.totalSets)")
                        .font(.caption.bold())
                }
            } minimal: {
                Image(systemName: "dumbbell")
                    .foregroundStyle(.blue)
            }
            .widgetURL(WellnessDeepLink.workouts.url)
        }
        // `.small` is the Apple Watch Smart Stack (and CarPlay): the activity shows
        // on the wrist without a Watch app.
        .supplementalActivityFamilies([.small, .medium])
    }
}

/// Lock screen (`.medium`) or the Watch Smart Stack (`.small`).
struct WorkoutActivityFamilyView: View {
    @Environment(\.activityFamily) private var family
    @Environment(\.locale) private var locale
    let state: WorkoutActivityAttributes.ContentState
    let attributes: WorkoutActivityAttributes

    var body: some View {
        Group {
            switch family {
            case .small:
                WorkoutWatchView(state: state)
            default:
                WorkoutLiveActivityView(state: state, attributes: attributes)
                    .padding()
            }
        }
        // One phrase: "סקוואט, סט 2 מתוך 4, מנוחה עד 10:42" (a time, so it never goes stale).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(WidgetSpeech.workout(
            exercise: state.exerciseName, set: state.currentSet, of: state.totalSets,
            restUntil: state.restEndDate, locale: locale)))
    }
}

/// The wrist (Apple Watch Smart Stack, no Watch app — P2): one glance answers
/// "how long do I rest" or "what am I on". Resting: a big orange countdown with
/// the exercise under it; working: the exercise big. The set count heads both.
/// Leading alignment, so it reads right to left in Hebrew.
struct WorkoutWatchView: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: state.restEndDate == nil ? "dumbbell.fill" : "timer")
                    .foregroundStyle(state.restEndDate == nil ? .blue : .orange)
                Text(state.restEndDate == nil ? "Working" : "Rest")
                    .font(.caption2.bold())
                    .foregroundStyle(state.restEndDate == nil ? .green : .orange)
                Spacer(minLength: 4)
                Text("Set \(state.currentSet)/\(state.totalSets)")
                    .font(.caption2.bold().monospacedDigit())
            }
            if let restEnd = state.restEndDate {
                RestCountdown(end: restEnd)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(verbatim: state.exerciseName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(verbatim: state.exerciseName)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
    }
}

/// The template name, or a localized "Workout" for a session with no template.
struct WorkoutTitleLabel: View {
    let templateName: String

    var body: some View {
        Label {
            if templateName.isEmpty {
                Text("Workout")
            } else {
                Text(verbatim: templateName)
            }
        } icon: {
            Image(systemName: "dumbbell")
        }
    }
}

struct WorkoutLiveActivityView: View {
    let state: WorkoutActivityAttributes.ContentState
    let attributes: WorkoutActivityAttributes

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                WorkoutTitleLabel(templateName: attributes.templateName)
                    .font(.subheadline.bold())
                Spacer()
                Text("Set \(state.currentSet)/\(state.totalSets)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text(state.exerciseName)
                    .font(.headline)
                Spacer()
                if let restEnd = state.restEndDate {
                    Label {
                        RestCountdown(end: restEnd)
                            .font(.title3.bold().monospacedDigit())
                    } icon: {
                        Image(systemName: "timer")
                    }
                    .foregroundStyle(.orange)
                } else {
                    Text("Working")
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.green.opacity(0.2))
                        .foregroundStyle(.green)
                        .clipShape(Capsule())
                }
            }

            HStack {
                Text("Started \(attributes.startedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }
}

/// `Text(timerInterval:)` traps when the range's upper bound is before its lower
/// bound, so a rest that has already ended must never build a `now...end` range.
func restCountdownRange(end: Date, now: Date = .now) -> ClosedRange<Date>? {
    end > now ? now...end : nil
}

struct RestCountdown: View {
    let end: Date

    var body: some View {
        if let range = restCountdownRange(end: end) {
            Text(timerInterval: range, countsDown: true)
        } else {
            Text("0:00")
        }
    }
}
