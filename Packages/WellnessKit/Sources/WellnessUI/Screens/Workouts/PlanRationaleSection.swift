import SwiftUI
import WellnessDomain

/// "Why this plan" (W-4): three plain lines under a generated template — the
/// split, sets × reps with rest, and how to progress. Paragraph text, so it keeps
/// the leading alignment of the form it sits in (docs/UI_ALIGNMENT.md).
struct PlanRationaleSection: View {
    let rationale: PlanRationale

    var body: some View {
        Section {
            line("square.grid.2x2", splitLine)
            line("repeat", schemeLine)
            line("chart.line.uptrend.xyaxis", progressLine)
        } header: {
            Text("whyThisPlan", bundle: .module)
        }
    }

    private func line(_ icon: String, _ text: String) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
        }
    }

    private var splitLine: String {
        guard let split = rationale.split else {
            return String(localized: "whyPlanPhysio", bundle: .module)
        }
        let name = String(format: String(localized: "whyPlanSplit", bundle: .module), Self.label(split))
        let n = rationale.sessionsPerMusclePerWeek
        return name + " " + String(localized: "\(n) muscle sessions per week", bundle: .module)
    }

    private var schemeLine: String {
        let scheme = String(format: String(localized: "whyPlanSetsReps", bundle: .module), rationale.sets, rationale.reps)
        let rest = rationale.hasTwoRests
            ? String(format: String(localized: "whyPlanRestTwo", bundle: .module),
                     formatRest(rationale.longRestSeconds), formatRest(rationale.shortRestSeconds))
            : String(format: String(localized: "whyPlanRestOne", bundle: .module), formatRest(rationale.longRestSeconds))
        return scheme + " " + rest
    }

    private var progressLine: String {
        if rationale.isPhysio { return String(localized: "whyPlanProgressPhysio", bundle: .module) }
        return String(format: String(localized: "whyPlanProgress", bundle: .module),
                      rationale.repsInReserve, rationale.reps,
                      rationale.incrementKg.formatted(.number.precision(.fractionLength(0...1))))
    }

    static func label(_ split: WorkoutSplit) -> String {
        switch split {
        case .fullBody: String(localized: "splitFullBody", bundle: .module)
        case .upperLower: String(localized: "splitUpperLower", bundle: .module)
        case .upperLowerPushPullLegs: String(localized: "splitUpperLowerPushPullLegs", bundle: .module)
        case .pushPullLegs: String(localized: "splitPushPullLegs", bundle: .module)
        }
    }
}
