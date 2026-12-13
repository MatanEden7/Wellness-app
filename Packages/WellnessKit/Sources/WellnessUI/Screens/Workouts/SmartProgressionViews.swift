import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

// W-7 smart progression (Pro, `ProFeatures.smartProgression`): the "your plan
// adjusted" note and the deload banner on a session, and a template's history.
// Cards and summaries are centered (docs/UI_ALIGNMENT.md); the history is a list.

/// One change as a sentence: "Bench press: 60 kg → 62.5 kg — every rep done".
enum SmartProgressionText {
    static func line(
        _ change: SmartProgression.Change, exerciseName: String, unit: String, suggestedName: String?
    ) -> String {
        var text: String
        switch change.reason {
        case .harderVariation:
            let reps = change.to.reps ?? 0
            if let suggestedName {
                text = String(format: String(localized: "progressionHarderTry", bundle: .module),
                              exerciseName, reps, suggestedName)
            } else if ExerciseUnit(legacy: unit) == .band {
                text = String(format: String(localized: "progressionHarderBand", bundle: .module), exerciseName, reps)
            } else {
                text = String(format: String(localized: "progressionHarderGeneric", bundle: .module), exerciseName, reps)
            }
        default:
            let (from, to) = values(change, unit: unit)
            text = String(format: String(localized: "progressionFromTo", bundle: .module), exerciseName, from, to)
                + " — " + reason(change.reason)
        }
        if change.overridesHandSet {
            text += " " + String(localized: "progressionWasYourValue", bundle: .module)
        }
        return text
    }

    /// The values that changed: the weight when it moved, else the reps.
    private static func values(_ change: SmartProgression.Change, unit: String) -> (String, String) {
        func weight(_ p: SmartProgression.Prescription) -> String {
            "\(formatWeight(p.weight ?? 0)) \(weightUnitLabel(unit))"
        }
        func reps(_ p: SmartProgression.Prescription) -> String {
            String(localized: "\(p.reps ?? 0) reps", bundle: .module)
        }
        let weightMoved = abs(change.weightDelta) > 0.001
        let repsMoved = change.repsDelta != 0
        switch (weightMoved, repsMoved) {
        case (true, false): return (weight(change.from), weight(change.to))
        case (false, _): return (reps(change.from), reps(change.to))
        case (true, true):
            return (weight(change.from) + " × " + reps(change.from), weight(change.to) + " × " + reps(change.to))
        }
    }

    static func reason(_ reason: SmartProgression.Reason) -> String {
        switch reason {
        case .hitAllReps: String(localized: "progressionReasonHitAllReps", bundle: .module)
        case .repsUp: String(localized: "progressionReasonRepsUp", bundle: .module)
        case .topOfRange: String(localized: "progressionReasonTopOfRange", bundle: .module)
        case .missedThreeTimes: String(localized: "progressionReasonMissed", bundle: .module)
        case .foundYourWeight: String(localized: "progressionReasonFoundWeight", bundle: .module)
        case .keptYourValue: String(localized: "progressionReasonKept", bundle: .module)
        case .harderVariation: ""
        }
    }

    static func deloadReason(_ deload: SmartProgression.Deload) -> String {
        switch deload.reason {
        case .scheduled: String(localized: "deloadScheduled", bundle: .module)
        case .stalled: String(localized: "deloadStalled", bundle: .module)
        }
    }
}

/// "Your plan adjusted": what changed since this template's last session and why.
struct PlanAdjustedCard: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    let changes: [SmartProgression.Change]
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Spacer(minLength: 28)
                Label(String(localized: "planAdjustedTitle", bundle: .module), systemImage: "chart.line.uptrend.xyaxis")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("close", bundle: .module))
            }
            ForEach(changes) { change in
                Text(line(change))
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.08)))
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("session.planAdjusted")
    }

    private func line(_ change: SmartProgression.Change) -> String {
        let exercise = workoutStore.exercise(byId: change.exerciseId)
        return SmartProgressionText.line(
            change, exerciseName: exercise?.name ?? "", unit: exercise?.unit ?? "kg",
            suggestedName: change.suggestedExerciseId.flatMap { workoutStore.exercise(byId: $0)?.name })
    }
}

/// A deload week: lighter on purpose, and why.
struct DeloadBanner: View {
    let deload: SmartProgression.Deload

    var body: some View {
        VStack(spacing: 4) {
            Label(String(localized: "deloadTitle", bundle: .module), systemImage: "leaf.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)
            Text(SmartProgressionText.deloadReason(deload))
                .font(.footnote)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(String(format: String(localized: "deloadUntil", bundle: .module),
                        deload.until.formatted(.dateTime.weekday(.wide).day().month(.wide))))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.08)))
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("session.deload")
    }
}

/// Every adjustment smart progression made to one template, newest first.
struct PlanChangeHistoryScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    let changes: [SmartProgression.Change]

    var body: some View {
        List {
            Section {
                ForEach(changes) { change in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line(change))
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(change.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("planHistoryFooter", bundle: .module)
            }
        }
        .navigationTitle(Text("planHistoryTitle", bundle: .module))
    }

    private func line(_ change: SmartProgression.Change) -> String {
        let exercise = workoutStore.exercise(byId: change.exerciseId)
        return SmartProgressionText.line(
            change, exerciseName: exercise?.name ?? "", unit: exercise?.unit ?? "kg",
            suggestedName: change.suggestedExerciseId.flatMap { workoutStore.exercise(byId: $0)?.name })
    }
}
