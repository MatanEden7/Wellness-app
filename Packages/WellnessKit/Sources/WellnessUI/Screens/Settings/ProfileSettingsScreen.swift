import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct ProfileSettingsScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.dismiss) private var dismiss

    @State private var sex = "male"
    @State private var ageYears = 25
    @State private var heightCm = 175
    @State private var weightKg: Double = 75.0
    @State private var goal = "maintenance"
    @State private var activityLevel = "moderate"
    @State private var trainingDays = 3
    @State private var experience = "beginner"
    @State private var dietType = "omnivore"
    @State private var mealCount = "3"
    @State private var isSaving = false
    @State private var showDeleteConfirm = false

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(String(localized: "onboardingSex", bundle: .module), selection: $sex) {
                    Text("onboardingMale", bundle: .module).tag("male")
                    Text("onboardingFemale", bundle: .module).tag("female")
                }
                Stepper(value: $ageYears, in: 13...100) {
                    HStack {
                        Text("age", bundle: .module)
                        Spacer()
                        Text("\(ageYears)").foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $heightCm, in: 100...250) {
                    HStack {
                        Text("height", bundle: .module)
                        Spacer()
                        Text("\(heightCm) \(String(localized: "heightUnit", bundle: .module))").foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Text("weight", bundle: .module)
                    Spacer()
                    TextField(String(localized: "kg", bundle: .module), value: $weightKg, format: .number)
                        .frame(width: 80)
                        .multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    Text("kg", bundle: .module).foregroundStyle(.secondary)
                }
            } header: {
                Text("physical", bundle: .module)
            }

            Section {
                Picker(String(localized: "onboardingGoalLabel", bundle: .module), selection: $goal) {
                    Text("onboardingGoalFatLoss", bundle: .module).tag("fat_loss")
                    Text("onboardingGoalMuscleBuild", bundle: .module).tag("muscle_gain")
                    Text("onboardingGoalMaintenance", bundle: .module).tag("maintenance")
                    Text("muscleRehab", bundle: .module).tag("mobility_rehab")
                }
                Picker(String(localized: "activity", bundle: .module), selection: $activityLevel) {
                    Text("onboardingActivitySedentary", bundle: .module).tag("sedentary")
                    Text("onboardingActivityLight", bundle: .module).tag("light")
                    Text("onboardingActivityModerate", bundle: .module).tag("moderate")
                    Text("onboardingActivityActive", bundle: .module).tag("active")
                    Text("onboardingActivityVeryActive", bundle: .module).tag("very_active")
                }
                Stepper(value: $trainingDays, in: 1...7) {
                    HStack {
                        Text("trainingDaysPerWeek", bundle: .module)
                        Spacer()
                        Text("\(trainingDays)").foregroundStyle(.secondary)
                    }
                }
                Picker(String(localized: "experience", bundle: .module), selection: $experience) {
                    Text("beginner", bundle: .module).tag("beginner")
                    Text("intermediate", bundle: .module).tag("intermediate")
                    Text("advanced", bundle: .module).tag("advanced")
                }
            } header: {
                Text("goalsAndTraining", bundle: .module)
            }

            Section {
                Picker(String(localized: "onboardingDietType", bundle: .module), selection: $dietType) {
                    Text("onboardingDietOmnivore", bundle: .module).tag("omnivore")
                    Text("vegetarian", bundle: .module).tag("vegetarian")
                    Text("vegan", bundle: .module).tag("vegan")
                    Text("pescatarian", bundle: .module).tag("pescatarian")
                    Text("keto", bundle: .module).tag("keto")
                    Text("paleo", bundle: .module).tag("paleo")
                }
                Picker(String(localized: "mealsPerDayPicker", bundle: .module), selection: $mealCount) {
                    Text("onboardingMeals2", bundle: .module).tag("2")
                    Text("onboardingMeals3", bundle: .module).tag("3")
                    Text("onboardingMeals4", bundle: .module).tag("4")
                    Text("if168", bundle: .module).tag("intermittent_fasting_16_8")
                }
            } header: {
                Text("diet", bundle: .module)
            }

            let targets = SetupEngine.calculateTargets(
                sex: sex, weightKg: weightKg, heightCm: heightCm,
                ageYears: ageYears, goal: goal, activityLevel: activityLevel
            )
            Section {
                LabeledContent(String(localized: "onboardingBMR", bundle: .module), value: "\(Int(targets.bmr)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "onboardingTDEE", bundle: .module), value: "\(Int(targets.tdee)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "calorieTarget", bundle: .module), value: "\(Int(targets.calorieTarget)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(Int(targets.proteinG)))
                LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(Int(targets.fatG)))
                LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(Int(targets.carbsG)))
            } header: {
                Text("computedTargetsPreview", bundle: .module)
            }

            Section {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Text("deleteProfile", bundle: .module)
                }
            }
        }
        .navigationTitle(Text("profile", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(isSaving)
            }
        }
        .confirmationDialog(Text("deleteProfileQuestion", bundle: .module), isPresented: $showDeleteConfirm) {
            Button(role: .destructive) {
                Task {
                    try? await profileStore.delete()
                    dismiss()
                }
            } label: {
                Text("delete", bundle: .module)
            }
        } message: {
            Text("deleteProfileWarning", bundle: .module)
        }
        .onAppear {
            if let p = profileStore.profile {
                sex = p.sex
                ageYears = p.ageYears
                heightCm = p.heightCm
                weightKg = p.weightKg
                goal = p.goal
                activityLevel = p.activityLevel
                trainingDays = p.trainingDaysPerWeek
                experience = p.trainingExperience
                dietType = p.dietType
                mealCount = p.mealCountPerDay
            }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        guard let existing = profileStore.profile else { return }
        let profile = SetupEngine.createUserProfile(
            sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg,
            goal: goal, activityLevel: activityLevel,
            trainingDaysPerWeek: trainingDays, trainingExperience: experience,
            equipment: existing.equipment, dietType: dietType,
            mealCountPerDay: mealCount, exclusions: existing.exclusions,
            injuries: existing.injuries
        )
        try? await profileStore.save(profile)
        dismiss()
    }
}
