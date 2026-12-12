import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessStores

/// W-3: pick a similar exercise to stand in for `original` — same movement
/// pattern, fits the user's equipment and injuries, best matches first. Used by
/// the workout session (with "also change it in the plan") and the template editor.
struct ExerciseSwapSheet: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.dismiss) private var dismiss

    let original: Exercise
    /// Exercises already in the workout or template.
    let excluding: Set<String>
    /// Shows the "also change it in the plan" switch (a session started from a template).
    let offersPlanChange: Bool
    let onSwap: (_ replacement: Exercise, _ alsoInPlan: Bool) -> Void

    @State private var alsoInPlan = false

    private var candidates: [ExerciseSwap.Candidate] {
        ExerciseSwap.candidates(
            for: original, in: workoutStore.allExercises,
            profile: profileStore.profile, excluding: excluding
        )
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 4) {
                    Text(String(format: String(localized: "swapInsteadOf", bundle: .module), original.name))
                        .font(.headline)
                    Text("swapKeepsPrescription", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }

            if offersPlanChange {
                Section {
                    Toggle(isOn: $alsoInPlan) {
                        Text("swapAlsoInPlan", bundle: .module)
                    }
                } footer: {
                    if !alsoInPlan {
                        Text("swapAlsoInPlanFooter", bundle: .module)
                    }
                }
            }

            Section {
                let options = candidates
                if options.isEmpty {
                    Text("swapNoCandidates", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(options.enumerated()), id: \.element.exercise.id) { index, option in
                        Button {
                            onSwap(option.exercise, alsoInPlan)
                            dismiss()
                        } label: {
                            HStack {
                                ExerciseRow(exercise: option.exercise)
                                Spacer()
                                if index == 0 {
                                    Text("swapBestMatch", bundle: .module)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                }
            }
        }
        .navigationTitle(Text("swapExercise", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
        }
        .task { await workoutStore.loadExercises() }
    }
}
