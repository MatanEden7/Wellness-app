import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain
import WellnessServices

public struct ProfileSettingsScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(\.contentRegenerator) private var regenerator
    @Environment(\.dismiss) private var dismiss

    @State private var sex = "male"
    @State private var ageYears = 25
    @State private var heightCm = 175
    @State private var weightKg: Double = 75.0
    @State private var goal = "maintenance"
    @State private var activityLevel = "moderate"
    @State private var trainingDays = 3
    @State private var experience = "beginner"
    @State private var sessionMinutes = Preferences.defaultSessionLengthMinutes
    @State private var equipment: Set<Equipment> = []
    @State private var exclusions: Set<String> = []
    @State private var injuries: Set<BodyPart> = []
    @State private var dietType = "omnivore"
    @State private var mealCount = "3"
    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    @State private var weightValid = true
    @State private var saveError: String?
    @State private var useCustomGoals = false
    @State private var kcalText = ""
    @State private var proteinText = ""
    @State private var carbsText = ""
    @State private var fatText = ""

    public init() {}

    public var body: some View {
        Form {
            Section {
                Picker(String(localized: "onboardingSex", bundle: .module), selection: $sex) {
                    Text("onboardingMale", bundle: .module).tag("male")
                    Text("onboardingFemale", bundle: .module).tag("female")
                    Text("onboardingSexOther", bundle: .module).tag("other")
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
                WeightInput(weightKg: $weightKg, isValid: $weightValid)
            } header: {
                Text("physical", bundle: .module)
            }

            Section {
                Picker(String(localized: "onboardingGoalLabel", bundle: .module), selection: $goal) {
                    if fatLossRestriction == nil || goal == "fat_loss" && !goalChangedByUser {
                        Text("onboardingGoalFatLoss", bundle: .module).tag("fat_loss")
                    }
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
                SessionLengthPicker(minutes: $sessionMinutes)
            } header: {
                Text("goalsAndTraining", bundle: .module)
            } footer: {
                if let restriction = fatLossRestriction {
                    Text(restriction == .underEighteen ? "fatLossUnderEighteenNote" : "fatLossUnderweightNote", bundle: .module)
                }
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

            // Skipped in onboarding → changed here (O-4).
            Section {
                ProfileDetailsEditor(
                    equipment: $equipment, exclusions: $exclusions, injuries: $injuries,
                    language: SetupFlags.resolvedContentLanguage()
                )
            }

            let targets = SetupEngine.calculateTargets(
                sex: sex, weightKg: weightKg, heightCm: heightCm,
                ageYears: ageYears, goal: goal, activityLevel: activityLevel,
                dietType: dietType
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

            goalOverrideSection(derived: targets)

            // Parked: one "Delete all my data" under Backup replaces it (FR-E).
            if ReleaseScope.separateDeleteButtons {
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Text("deleteProfile", bundle: .module)
                    }
                }
            }
        }
        .navigationTitle(Text("profile", bundle: .module))
        .onChange(of: fatLossRestriction == nil) { _, allowed in
            if !allowed && goal == "fat_loss" { goal = "maintenance" }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { Text("save", bundle: .module) }
                    .disabled(isSaving || !weightValid || !goalOverridesValid)
            }
        }
        .alert(
            Text("saveFailedTitle", bundle: .module),
            isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })
        ) {
            Button { saveError = nil } label: { Text("ok", bundle: .module) }
        } message: {
            Text(saveError ?? "")
        }
        .confirmationDialog(Text("deleteProfileQuestion", bundle: .module), isPresented: $showDeleteConfirm) {
            Button(role: .destructive) {
                Task {
                    do {
                        try await profileStore.delete()
                        // The warning promises a reset: setup must run again
                        // for the next profile, and overrides belong to this one.
                        SetupFlags.resetSetup()
                        Preferences().clearGoalOverrides()
                        await calendarStore.cancelAllNotifications()
                        dismiss()
                    } catch {
                        saveError = error.localizedDescription
                    }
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
                equipment = Set(p.equipment.compactMap(Equipment.forProfileId))
                exclusions = Set(p.exclusions)
                injuries = Set(p.injuries.compactMap(BodyPart.forProfileId))
            }
            let prefs = Preferences()
            sessionMinutes = prefs.sessionLengthMinutes
            useCustomGoals = [prefs.calorieOverride, prefs.proteinOverride, prefs.carbsOverride, prefs.fatOverride].contains { $0 != nil }
            kcalText = prefs.calorieOverride.map { String(Int($0)) } ?? ""
            proteinText = prefs.proteinOverride.map { String(Int($0)) } ?? ""
            carbsText = prefs.carbsOverride.map { String(Int($0)) } ?? ""
            fatText = prefs.fatOverride.map { String(Int($0)) } ?? ""
        }
    }

    /// The goal can't stay on fat loss once the person no longer qualifies.
    private var goalChangedByUser: Bool { goal != profileStore.profile?.goal }

    private var fatLossRestriction: GoalEligibility.Restriction? {
        GoalEligibility.fatLossRestriction(ageYears: ageYears, weightKg: weightKg, heightCm: heightCm)
    }

    // MARK: Nutrition goal overrides (GAP-2)

    private var goalOverridesValid: Bool {
        // A blank field means "use the derived value"; a filled one must be in range.
        !useCustomGoals || (
            GoalOverride.isBlankOrValid(kcalText, in: Preferences.calorieOverrideRange)
            && GoalOverride.isBlankOrValid(proteinText, in: Preferences.macroOverrideRange)
            && GoalOverride.isBlankOrValid(carbsText, in: Preferences.macroOverrideRange)
            && GoalOverride.isBlankOrValid(fatText, in: Preferences.macroOverrideRange)
        )
    }

    @ViewBuilder
    private func goalOverrideSection(derived targets: NutritionTargets) -> some View {
        Section {
            Toggle(String(localized: "customNutritionGoals", bundle: .module), isOn: $useCustomGoals)
            if useCustomGoals {
                goalField("calorieTarget", text: $kcalText, range: Preferences.calorieOverrideRange, placeholder: Int(targets.calorieTarget))
                goalField("protein", text: $proteinText, range: Preferences.macroOverrideRange, placeholder: Int(targets.proteinG))
                goalField("carbs", text: $carbsText, range: Preferences.macroOverrideRange, placeholder: Int(targets.carbsG))
                goalField("fat", text: $fatText, range: Preferences.macroOverrideRange, placeholder: Int(targets.fatG))
            }
        } header: {
            Text("nutritionGoals", bundle: .module)
        } footer: {
            Text("nutritionGoalsFooter", bundle: .module)
        }
    }

    private func goalField(_ label: LocalizedStringKey, text: Binding<String>, range: ClosedRange<Double>, placeholder: Int) -> some View {
        let invalid = !text.wrappedValue.isEmpty && GoalOverride.parse(text.wrappedValue, in: range) == nil
        return VStack(alignment: .trailing, spacing: 2) {
            HStack {
                Text(label, bundle: .module)
                Spacer()
                TextField(String(placeholder), text: text)
                    .frame(width: 90)
                    .multilineTextAlignment(.trailing)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
            }
            if invalid {
                Text("\(Int(range.lowerBound))–\(Int(range.upperBound))")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func generationInputsChanged(_ old: UserProfile, _ new: UserProfile) -> Bool {
        old.sex != new.sex || old.ageYears != new.ageYears || old.heightCm != new.heightCm
            || old.weightKg != new.weightKg || old.goal != new.goal
            || old.activityLevel != new.activityLevel
            || old.trainingDaysPerWeek != new.trainingDaysPerWeek
            || old.trainingExperience != new.trainingExperience
            || old.dietType != new.dietType || old.mealCountPerDay != new.mealCountPerDay
            || Set(old.equipment) != Set(new.equipment)
            || Set(old.exclusions) != Set(new.exclusions)
            || Set(old.injuries) != Set(new.injuries)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        guard let existing = profileStore.profile else { return }
        let profile = SetupEngine.createUserProfile(
            sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg,
            goal: goal, activityLevel: activityLevel,
            trainingDaysPerWeek: trainingDays, trainingExperience: experience,
            equipment: ProfileDetailsMerge.equipment(existing.equipment, edited: equipment),
            dietType: dietType, mealCountPerDay: mealCount,
            exclusions: ProfileDetailsMerge.ids(existing.exclusions, edited: exclusions),
            injuries: ProfileDetailsMerge.injuries(existing.injuries, edited: injuries)
        )
        do {
            try await profileStore.save(profile)
        } catch {
            Log.setup.error("profile save failed: \(error.localizedDescription, privacy: .public)")
            saveError = error.localizedDescription
            return
        }

        let prefs = Preferences()
        // Session length lives in preferences, not the profile (W-1); it must be
        // stored before regeneration reads it.
        let sessionLengthChanged = prefs.sessionLengthMinutes != sessionMinutes
        prefs.sessionLengthMinutes = sessionMinutes
        if useCustomGoals {
            prefs.calorieOverride = GoalOverride.parse(kcalText, in: Preferences.calorieOverrideRange)
            prefs.proteinOverride = GoalOverride.parse(proteinText, in: Preferences.macroOverrideRange)
            prefs.carbsOverride = GoalOverride.parse(carbsText, in: Preferences.macroOverrideRange)
            prefs.fatOverride = GoalOverride.parse(fatText, in: Preferences.macroOverrideRange)
        } else {
            prefs.clearGoalOverrides()
        }

        // Changing training days, diet or meals per day must change the plan,
        // not just the numbers (SET-5).
        if generationInputsChanged(existing, profile) || sessionLengthChanged {
            if !(await regenerator.profileChanged(profile)) {
                Log.setup.error("plan regeneration after profile edit did not complete")
            }
        }
        dismiss()
    }
}

/// Parses a nutrition-goal override; nil when it isn't a number in `range`.
enum GoalOverride {
    static func isBlankOrValid(_ text: String, in range: ClosedRange<Double>) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || parse(text, in: range) != nil
    }

    static func parse(_ text: String, in range: ClosedRange<Double>) -> Double? {
        guard let v = Double(text.trimmingCharacters(in: .whitespaces)), v.isFinite, range.contains(v) else { return nil }
        return v
    }
}
