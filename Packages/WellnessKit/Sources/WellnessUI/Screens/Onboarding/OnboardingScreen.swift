import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain

public struct OnboardingScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.dismiss) private var dismiss

    @State private var step = 0
    @State private var language: AppLanguage = Locale.preferredLanguages.first?.hasPrefix("he") == true ? .hebrew : .english
    @State private var sex = "male"
    @State private var ageYears = 25
    @State private var heightCm = 175
    @State private var weightKg = 75.0
    @State private var goal = "maintenance"
    @State private var activityLevel = "moderate"
    @State private var trainingDays = 3
    @State private var experience = "beginner"
    @State private var selectedEquipment: Set<Equipment> = []
    @State private var dietType = "omnivore"
    @State private var mealCount = "3"
    @State private var exclusions: Set<String> = []
    @State private var injuries: Set<BodyPart> = []
    @State private var generateSchedule = true
    @State private var isSaving = false

    private let totalSteps = 7

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step + 1), total: Double(totalSteps))
                .padding(.horizontal)
                .padding(.top, 8)

            Group {
                switch step {
                case 0: languageStep
                case 1: physicalStep
                case 2: goalStep
                case 3: equipmentStep
                case 4: dietStep
                case 5: injuryStep
                default: summaryStep
                }
            }
            .animation(.default, value: step)

            HStack {
                if step > 0 {
                    Button { step -= 1 } label: { Text("back", bundle: .module) }
                        .buttonStyle(.bordered)
                }
                Spacer()
                if step < totalSteps - 1 {
                    Button { step += 1 } label: { Text("next", bundle: .module) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button { Task { await save() } } label: { Text("onboardingComplete", bundle: .module) }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSaving)
                }
            }
            .padding()
        }
        .navigationTitle(Text("welcome", bundle: .module))
        .interactiveDismissDisabled()
    }

    // MARK: - Step 0: Language

    private var languageStep: some View {
        Form {
            Section {
                Picker(String(localized: "language", bundle: .module), selection: $language) {
                    Text("english", bundle: .module).tag(AppLanguage.english)
                    Text("hebrewLanguage", bundle: .module).tag(AppLanguage.hebrew)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("chooseLanguage", bundle: .module)
            }
        }
    }

    // MARK: - Step 1: Physical

    private var physicalStep: some View {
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
                    Text("kg", bundle: .module)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("aboutYou", bundle: .module)
            }
        }
    }

    // MARK: - Step 2: Goals + Training

    private var goalStep: some View {
        Form {
            Section {
                Picker(String(localized: "onboardingGoalLabel", bundle: .module), selection: $goal) {
                    Text("onboardingGoalFatLoss", bundle: .module).tag("fat_loss")
                    Text("onboardingGoalMuscleBuild", bundle: .module).tag("muscle_gain")
                    Text("onboardingGoalMaintenance", bundle: .module).tag("maintenance")
                    Text("muscleRehab", bundle: .module).tag("mobility_rehab")
                }
                .pickerStyle(.inline)
            } header: {
                Text("yourGoal", bundle: .module)
            }
            Section {
                Picker(String(localized: "activity", bundle: .module), selection: $activityLevel) {
                    Text("onboardingActivitySedentary", bundle: .module).tag("sedentary")
                    Text("onboardingActivityLight", bundle: .module).tag("light")
                    Text("onboardingActivityModerate", bundle: .module).tag("moderate")
                    Text("onboardingActivityActive", bundle: .module).tag("active")
                    Text("onboardingActivityVeryActive", bundle: .module).tag("very_active")
                }
                .pickerStyle(.inline)
            } header: {
                Text("onboardingActivityLevel", bundle: .module)
            }
            Section {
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
                Text("training", bundle: .module)
            }
        }
    }

    // MARK: - Step 3: Equipment

    private var equipmentStep: some View {
        Form {
            Section {
                Text("selectEquipment", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(Equipment.allCases, id: \.self) { item in
                    Toggle(equipmentLabel(item), isOn: Binding(
                        get: { selectedEquipment.contains(item) },
                        set: { on in
                            if on { selectedEquipment.insert(item) }
                            else { selectedEquipment.remove(item) }
                        }
                    ))
                }
            } header: {
                Text("onboardingEquipment", bundle: .module)
            }
        }
    }

    private func equipmentLabel(_ e: Equipment) -> String {
        switch e {
        case .bodyweight:  String(localized: "onboardingEquipmentBodyweight", bundle: .module)
        case .dumbbells:   String(localized: "onboardingEquipmentDumbbells", bundle: .module)
        case .barbellRack: String(localized: "onboardingEquipmentBarbell", bundle: .module)
        case .machines:    String(localized: "onboardingEquipmentMachines", bundle: .module)
        case .bands:       String(localized: "onboardingEquipmentBands", bundle: .module)
        case .kettlebells: String(localized: "onboardingEquipmentKettlebells", bundle: .module)
        case .cable:       String(localized: "onboardingEquipmentCable", bundle: .module)
        case .pullupBar:   String(localized: "onboardingEquipmentPullup", bundle: .module)
        }
    }

    private func exclusionLabel(_ id: String) -> String {
        switch id {
        case "dairy":     String(localized: "onboardingExclusionsDairy", bundle: .module)
        case "gluten":    String(localized: "onboardingExclusionsGluten", bundle: .module)
        case "nuts":      String(localized: "onboardingExclusionsNuts", bundle: .module)
        case "eggs":      String(localized: "onboardingExclusionsEggs", bundle: .module)
        case "shellfish": String(localized: "onboardingExclusionsShellfish", bundle: .module)
        case "soy":       String(localized: "onboardingExclusionsSoy", bundle: .module)
        default:          id.capitalized
        }
    }

    // MARK: - Step 4: Diet

    private var dietStep: some View {
        Form {
            Section {
                Picker(String(localized: "dietPickerLabel", bundle: .module), selection: $dietType) {
                    Text("onboardingDietOmnivore", bundle: .module).tag("omnivore")
                    Text("vegetarian", bundle: .module).tag("vegetarian")
                    Text("vegan", bundle: .module).tag("vegan")
                    Text("pescatarian", bundle: .module).tag("pescatarian")
                    Text("keto", bundle: .module).tag("keto")
                    Text("paleo", bundle: .module).tag("paleo")
                }
                .pickerStyle(.inline)
            } header: {
                Text("onboardingDietType", bundle: .module)
            }
            Section {
                Picker(String(localized: "mealsPerDayPicker", bundle: .module), selection: $mealCount) {
                    Text("onboardingMeals2", bundle: .module).tag("2")
                    Text("onboardingMeals3", bundle: .module).tag("3")
                    Text("onboardingMeals4", bundle: .module).tag("4")
                    Text("if168", bundle: .module).tag("intermittent_fasting_16_8")
                }
            } header: {
                Text("onboardingMealsPerDay", bundle: .module)
            }
            Section {
                ForEach(FoodTag.allergens, id: \.self) { tag in
                    if let exId = tag.exclusionId {
                        Toggle(isOn: Binding(
                            get: { exclusions.contains(exId) },
                            set: { on in
                                if on { exclusions.insert(exId) }
                                else { exclusions.remove(exId) }
                            }
                        )) {
                            Text(exclusionLabel(exId))
                        }
                    }
                }
            } header: {
                Text("onboardingExclusions", bundle: .module)
            }
        }
    }

    // MARK: - Step 5: Injuries

    private var injuryStep: some View {
        Form {
            Section {
                Text("selectInjuries", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(BodyPart.allCases, id: \.self) { part in
                    Toggle(part.label(language), isOn: Binding(
                        get: { injuries.contains(part) },
                        set: { on in
                            if on { injuries.insert(part) }
                            else { injuries.remove(part) }
                        }
                    ))
                }
            } header: {
                Text("onboardingInjuries", bundle: .module)
            }
        }
    }

    // MARK: - Step 6: Summary

    private var summaryStep: some View {
        let targets = SetupEngine.calculateTargets(
            sex: sex, weightKg: weightKg, heightCm: heightCm,
            ageYears: ageYears, goal: goal, activityLevel: activityLevel
        )
        return Form {
            Section {
                LabeledContent(String(localized: "onboardingSummarySex", bundle: .module), value: sex == "male" ? String(localized: "onboardingMale", bundle: .module) : String(localized: "onboardingFemale", bundle: .module))
                LabeledContent(String(localized: "onboardingSummaryAge", bundle: .module), value: "\(ageYears)")
                LabeledContent(String(localized: "onboardingSummaryHeight", bundle: .module), value: "\(heightCm) \(String(localized: "heightUnit", bundle: .module))")
                LabeledContent(String(localized: "onboardingSummaryWeight", bundle: .module), value: String(format: "%.1f \(String(localized: "kg", bundle: .module))", weightKg))
            } header: {
                Text("yourProfile", bundle: .module)
            }
            Section {
                LabeledContent(String(localized: "onboardingBMR", bundle: .module), value: "\(Int(targets.bmr)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "onboardingTDEE", bundle: .module), value: "\(Int(targets.tdee)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "calorieTarget", bundle: .module), value: "\(Int(targets.calorieTarget)) \(String(localized: "kcal", bundle: .module))")
                LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(Int(targets.proteinG)))
                LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(Int(targets.fatG)))
                LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(Int(targets.carbsG)))
            } header: {
                Text("computedTargets", bundle: .module)
            }
            Section {
                Toggle(String(localized: "generateSchedule", bundle: .module), isOn: $generateSchedule)
            }
            if isSaving {
                Section {
                    HStack {
                        ProgressView()
                        Text("settingUpPlan", bundle: .module)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Save

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        UserDefaults.standard.set(language.rawValue, forKey: "content_language")
        let profile = SetupEngine.createUserProfile(
            sex: sex,
            ageYears: ageYears,
            heightCm: heightCm,
            weightKg: weightKg,
            goal: goal,
            activityLevel: activityLevel,
            trainingDaysPerWeek: trainingDays,
            trainingExperience: experience,
            equipment: selectedEquipment.map(\.profileId),
            dietType: dietType,
            mealCountPerDay: mealCount,
            exclusions: Array(exclusions),
            injuries: injuries.map(\.profileId)
        )
        try? await profileStore.save(profile)
        dismiss()
    }
}
