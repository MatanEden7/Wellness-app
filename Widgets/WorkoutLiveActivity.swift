import ActivityKit
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessExtensionUI

struct WorkoutLiveActivity: Widget {
    let kind = "WorkoutLiveActivity"

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutActivityFamilyView(state: context.state, attributes: context.attributes, isStale: context.isStale)
                .widgetURL(WellnessDeepLink.workouts.url)
        } dynamicIsland: { context in
            let values = WorkoutActivityValues(context)
            let now = phase(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    WorkoutIslandLeading(templateName: values.templateName)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    WorkoutIslandTrailing(values: values)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    WorkoutIslandBottom(values: values, phase: now)
                }
            } compactLeading: {
                Image(systemName: "dumbbell")
                    .foregroundStyle(.blue)
            } compactTrailing: {
                WorkoutIslandCompactTrailing(values: values, phase: now)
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

/// Lock screen (`.medium`) or the Watch Smart Stack (`.small`). The layouts are in
/// WellnessExtensionUI (tested there).
struct WorkoutActivityFamilyView: View {
    @Environment(\.activityFamily) private var family
    @Environment(\.locale) private var locale
    let state: WorkoutActivityAttributes.ContentState
    let attributes: WorkoutActivityAttributes
    var isStale = false

    private var phase: WorkoutActivityPhase {
        WorkoutActivityPhase.phase(restEnd: state.restEndDate, isStale: isStale, now: .now)
    }

    private var values: WorkoutActivityValues { WorkoutActivityValues(state: state, attributes: attributes) }

    var body: some View {
        Group {
            switch family {
            case .small:
                WorkoutWatchView(values: values, phase: phase)
            default:
                WorkoutLiveActivityView(values: values, phase: phase)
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

extension WorkoutActivityValues {
    init(state: WorkoutActivityAttributes.ContentState, attributes: WorkoutActivityAttributes) {
        self.init(templateName: attributes.templateName, startedAt: attributes.startedAt, exerciseName: state.exerciseName,
                  currentSet: state.currentSet, totalSets: state.totalSets, restEndDate: state.restEndDate)
    }

    init(_ context: ActivityViewContext<WorkoutActivityAttributes>) {
        self.init(state: context.state, attributes: context.attributes)
    }
}

private func phase(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> WorkoutActivityPhase {
    WorkoutActivityPhase.phase(restEnd: context.state.restEndDate, isStale: context.isStale, now: .now)
}
