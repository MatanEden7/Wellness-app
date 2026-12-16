import ActivityKit
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices

struct WorkoutLiveActivity: Widget {
    let kind = "WorkoutLiveActivity"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutActivityFamilyView(state: context.state, attributes: context.attributes, isStale: context.isStale)
                .widgetURL(WellnessDeepLink.workouts.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    WorkoutTitleLabel(templateName: context.attributes.templateName)
                        .font(.caption)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Set \(context.state.currentSet)/\(context.state.totalSets)")
                        .font(.caption.bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    switch phase(context) {
                    case .resting(let range):
                        HStack {
                            Image(systemName: "timer")
                            RestTimer(range: range)
                                .font(.title2.bold().monospacedDigit())
                            Spacer()
                            Text(verbatim: context.state.exerciseName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    case let other:
                        HStack {
                            Text(verbatim: context.state.exerciseName)
                                .font(.headline)
                            Spacer()
                            WorkoutPhaseBadge(phase: other)
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell")
                    .foregroundStyle(.blue)
            } compactTrailing: {
                if case .resting(let range) = phase(context) {
                    RestTimer(range: range)
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: 44)
                } else {
                    Text(verbatim: "\(context.state.currentSet)/\(context.state.totalSets)")
                        .font(.caption.bold().monospacedDigit())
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
    var isStale = false

    private var phase: WorkoutActivityPhase {
        WorkoutActivityPhase.phase(restEnd: state.restEndDate, isStale: isStale, now: .now)
    }

    var body: some View {
        Group {
            switch family {
            case .small:
                WorkoutWatchView(state: state, phase: phase)
            default:
                WorkoutLiveActivityView(state: state, attributes: attributes, phase: phase)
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
    var phase: WorkoutActivityPhase = .working

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                WorkoutPhaseBadge(phase: phase, compact: true)
                Spacer(minLength: 4)
                Text("Set \(state.currentSet)/\(state.totalSets)")
                    .font(.caption2.bold().monospacedDigit())
            }
            if case .resting(let range) = phase {
                RestTimer(range: range)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(verbatim: state.exerciseName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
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
    var phase: WorkoutActivityPhase = .working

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
                Text(verbatim: state.exerciseName)
                    .font(.headline)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                if case .resting(let range) = phase {
                    Label {
                        RestTimer(range: range)
                            .font(.title3.bold().monospacedDigit())
                    } icon: {
                        Image(systemName: "timer")
                    }
                    .foregroundStyle(.orange)
                } else {
                    WorkoutPhaseBadge(phase: phase)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(phase == .working ? Color.green.opacity(0.2) : Color.secondary.opacity(0.15))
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

/// A running rest's countdown. The range comes from `WorkoutActivityPhase` (never
/// inverted: `Text(timerInterval:)` traps on that). Digits stay left to right in Hebrew:
/// a run of digits and ':' is one LTR run under the bidi rules.
struct RestTimer: View {
    let range: ClosedRange<Date>

    var body: some View {
        Text(timerInterval: range, countsDown: true)
            .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// "Working", "Rest", "Rest over" or "Open the app to update", with its colour.
struct WorkoutPhaseBadge: View {
    let phase: WorkoutActivityPhase
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            if compact { Image(systemName: icon).foregroundStyle(iconColor) }
            Text(title)
                .font(compact ? .caption2.bold() : .caption.bold())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var title: LocalizedStringKey {
        switch phase {
        case .resting: "Rest"
        case .restOver: "Rest over"
        case .working: "Working"
        case .idle: "Open the app to update"
        }
    }
    private var color: Color {
        switch phase {
        case .resting, .restOver: .orange
        case .working: .green
        case .idle: .secondary
        }
    }
    private var icon: String {
        switch phase {
        case .resting, .restOver: "timer"
        case .working: "dumbbell.fill"
        case .idle: "arrow.clockwise"
        }
    }
    private var iconColor: Color { phase == .working ? .blue : color }
}

private func phase(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> WorkoutActivityPhase {
    WorkoutActivityPhase.phase(restEnd: context.state.restEndDate, isStale: context.isStale, now: .now)
}
