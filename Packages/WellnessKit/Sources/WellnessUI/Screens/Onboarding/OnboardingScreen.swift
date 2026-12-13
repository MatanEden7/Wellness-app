import SwiftUI
import WellnessModels
import WellnessStores
import WellnessDomain
import WellnessServices

/// First run (docs/FEATURE_BRIEFS.md §19): welcome → goal and training → body
/// details (or Apple Health) → optional equipment / diet / injuries → the plan
/// in plain words → reminder soft-ask, which finishes.
public struct OnboardingScreen: View {
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(HealthFeatureStore.self) private var health
    @Environment(\.dismiss) private var dismiss
    /// "What do you want to track?" on the goal step (L14, option 2).
    @Environment(\.showsAreaChoices) private var showsAreaChoices

    /// The language step is skipped when the release runs in one language (ReleaseScope).
    @State private var step = OnboardingStep.steps(fixedLanguage: ReleaseScope.fixedLanguage)[0]
    /// What the person tracks: everything until they untick something.
    @State private var areas = AreaChoices.allOn
    @State private var language: AppLanguage = ReleaseScope.fixedLanguage
        ?? (Locale.preferredLanguages.first?.hasPrefix("he") == true ? .hebrew : .english)
    @State private var sex = "male"
    @State private var ageYears = 25
    @State private var heightCm = 175
    @State private var weightKg = 75.0
    @State private var goal = "maintenance"
    @State private var activityLevel = "moderate"
    @State private var trainingDays = 3
    @State private var experience = "beginner"
    @State private var sessionMinutes = Preferences.defaultSessionLengthMinutes
    @State private var selectedEquipment = OnboardingDefaults.equipment
    @State private var dietType = OnboardingDefaults.dietType
    @State private var mealCount = OnboardingDefaults.mealCount
    @State private var exclusions = OnboardingDefaults.exclusions
    @State private var injuries = OnboardingDefaults.injuries
    @State private var generateSchedule = true
    @State private var isSaving = false
    @State private var weightValid = true
    @State private var saveError: String?
    /// Fat loss was picked first, then the body details ruled it out (O-2).
    @State private var fatLossWasReset = false
    @State private var healthFill: HealthFillResult?
    /// Bumped when Health fills the weight so the field shows the new value.
    @State private var weightFieldID = 0

    enum HealthFillResult { case filled, nothing }

    public init() {}

    /// Opens on `step` with `areas` ticked: render tests of a later step.
    init(startingAt step: OnboardingStep, areas: AreaChoices = .allOn) {
        _step = State(initialValue: step)
        _areas = State(initialValue: areas)
    }

    /// The areas that shape the flow; everything while the question is off.
    private var tracked: AreaChoices { showsAreaChoices ? areas : .allOn }

    /// The steps for what the person tracks: no equipment / injuries without
    /// workouts, no diet without meals (L14).
    private var steps: [OnboardingStep] {
        OnboardingStep.steps(fixedLanguage: ReleaseScope.fixedLanguage, areas: tracked)
    }

    private var stepIndex: Int { steps.firstIndex(of: step) ?? 0 }
    private var isFirstStep: Bool { stepIndex == 0 }

    /// Progress counts the questions, not the welcome screen.
    private var progressSteps: [OnboardingStep] { steps.filter { $0 != .welcome } }

    public var body: some View {
        VStack(spacing: 0) {
            if step != .welcome, let index = progressSteps.firstIndex(of: step) {
                ProgressView(value: Double(index + 1), total: Double(progressSteps.count))
                    .padding(.horizontal)
                    .padding(.top, 8)
            }

            Group {
                switch step {
                case .language: languageStep
                case .welcome: welcomeStep
                case .goal: goalStep
                case .body: bodyStep
                case .equipment: equipmentStep
                case .diet: dietStep
                case .injuries: injuryStep
                case .summary: summaryStep
                case .reminders: remindersStep
                }
            }
            .animation(.default, value: step)

            if step != .welcome {
                bottomBar
            }
        }
        .navigationTitle(step == .welcome ? Text(verbatim: "") : Text("welcome", bundle: .module))
        .interactiveDismissDisabled()
        .onChange(of: fatLossRestriction == nil) { _, allowed in
            // The goal can't stay on a choice the person is no longer offered.
            if !allowed && goal == "fat_loss" {
                goal = "maintenance"
                fatLossWasReset = true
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
    }

    // MARK: - Navigation

    private func go(_ delta: Int) {
        let next = stepIndex + delta
        guard steps.indices.contains(next) else { return }
        step = steps[next]
    }

    @ViewBuilder
    private var bottomBar: some View {
        VStack(spacing: 4) {
            if step.isSkippable {
                // Optional details keep a working default (O-4).
                Button { skipCurrentStep() } label: {
                    Text("skipChangeLater", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("onboarding.skip")
            }
            HStack {
                if !isFirstStep {
                    Button { go(-1) } label: { Text("back", bundle: .module) }
                        .buttonStyle(.bordered)
                        .disabled(isSaving)
                }
                Spacer()
                // The reminder step finishes with its own two buttons (O-6).
                if step != .reminders {
                    Button { go(1) } label: { Text("next", bundle: .module) }
                        .buttonStyle(.borderedProminent)
                        .disabled(step == .body && !weightValid)
                        .accessibilityIdentifier("onboarding.next")
                }
            }
        }
        .padding()
    }

    private func skipCurrentStep() {
        switch step {
        case .equipment: selectedEquipment = OnboardingDefaults.equipment
        case .diet:
            dietType = OnboardingDefaults.dietType
            mealCount = OnboardingDefaults.mealCount
            exclusions = OnboardingDefaults.exclusions
        case .injuries: injuries = OnboardingDefaults.injuries
        default: break
        }
        go(1)
    }

    // MARK: - Language (only when the release offers a choice)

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

    // MARK: - Welcome (O-1)

    private var welcomeStep: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("wellnessX", bundle: .module)
                .font(.largeTitle.bold())
            Text("welcomeValueLine", bundle: .module)
                .font(.title3)
                .multilineTextAlignment(.center)
            Label {
                Text("welcomePrivacyLine", bundle: .module)
            } icon: {
                Image(systemName: "lock.fill")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Spacer()
            Button { go(1) } label: {
                Text("welcomeStart", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("onboarding.start")
            Text("welcomeTimeHint", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Goal + training (O-2, W-1)

    private var goalStep: some View {
        Form {
            if showsAreaChoices {
                OnboardingAreasSection(areas: $areas)
            }
            Section {
                Picker(String(localized: "onboardingGoalLabel", bundle: .module), selection: $goal) {
                    if fatLossRestriction == nil {
                        Text("onboardingGoalFatLoss", bundle: .module).tag("fat_loss")
                    }
                    Text("onboardingGoalMuscleBuild", bundle: .module).tag("muscle_gain")
                    Text("onboardingGoalMaintenance", bundle: .module).tag("maintenance")
                    Text("muscleRehab", bundle: .module).tag("mobility_rehab")
                }
                .pickerStyle(.inline)
            } header: {
                Text("yourGoal", bundle: .module)
            } footer: {
                if let restriction = fatLossRestriction {
                    Text(restriction == .underEighteen ? "fatLossUnderEighteenNote" : "fatLossUnderweightNote", bundle: .module)
                }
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
            // Training questions only for someone tracking workouts (L14).
            if tracked.workouts {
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
                SessionLengthPicker(minutes: $sessionMinutes)
            } header: {
                Text("training", bundle: .module)
            }
            }
        }
    }

    // MARK: - Body details (O-3)

    private var bodyStep: some View {
        Form {
            if health.isAvailable {
                Section {
                    Button { Task { await fillFromHealth() } } label: {
                        HStack {
                            Label {
                                Text("fillFromAppleHealth", bundle: .module)
                            } icon: {
                                Image(systemName: "heart.fill").foregroundStyle(.pink)
                            }
                            if health.isConnecting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(health.isConnecting)
                    .accessibilityIdentifier("onboarding.fillFromHealth")
                } footer: {
                    switch healthFill {
                    case .filled: Text("healthFilledNote", bundle: .module)
                    case .nothing: Text("healthNothingToFillNote", bundle: .module)
                    case nil: Text("fillFromAppleHealthFooter", bundle: .module)
                    }
                }
            }
            Section {
                Picker(String(localized: "onboardingSex", bundle: .module), selection: $sex) {
                    Text("onboardingMale", bundle: .module).tag("male")
                    Text("onboardingFemale", bundle: .module).tag("female")
                    Text("onboardingSexOther", bundle: .module).tag("other")
                }
                Stepper(value: $ageYears, in: OnboardingBody.ageRange) {
                    HStack {
                        Text("age", bundle: .module)
                        Spacer()
                        Text("\(ageYears)").foregroundStyle(.secondary)
                    }
                }
                Stepper(value: $heightCm, in: OnboardingBody.heightRange) {
                    HStack {
                        Text("height", bundle: .module)
                        Spacer()
                        Text("\(heightCm) \(String(localized: "heightUnit", bundle: .module))").foregroundStyle(.secondary)
                    }
                }
                WeightInput(weightKg: $weightKg, isValid: $weightValid)
                    .id(weightFieldID)
            } header: {
                Text("aboutYou", bundle: .module)
            } footer: {
                if fatLossWasReset, let restriction = fatLossRestriction {
                    Text(restriction == .underEighteen ? "fatLossUnderEighteenNote" : "fatLossUnderweightNote", bundle: .module)
                }
            }
        }
    }

    /// Asks Health only now, when the person tapped for it (O-3). Manual entry
    /// stays; whatever Health lacks keeps what is already in the fields.
    private func fillFromHealth() async {
        guard let profile = await health.readBodyProfile() else {
            healthFill = .nothing
            return
        }
        var body = OnboardingBody(sex: sex, ageYears: ageYears, heightCm: heightCm, weightKg: weightKg)
        let filled = body.apply(profile, now: Date())
        sex = body.sex
        ageYears = body.ageYears
        heightCm = body.heightCm
        if body.weightKg != weightKg {
            weightKg = body.weightKg
            weightFieldID += 1
        }
        healthFill = filled > 0 ? .filled : .nothing
    }

    private var fatLossRestriction: GoalEligibility.Restriction? {
        GoalEligibility.fatLossRestriction(ageYears: ageYears, weightKg: weightKg, heightCm: heightCm)
    }

    private func sexLabel(_ sex: String) -> String {
        switch sex {
        case "male": String(localized: "onboardingMale", bundle: .module)
        case "female": String(localized: "onboardingFemale", bundle: .module)
        default: String(localized: "onboardingSexOther", bundle: .module)
        }
    }

    // MARK: - Equipment (optional, O-4)

    private var equipmentStep: some View {
        Form {
            Section {
                Text("selectEquipment", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                EquipmentToggles(selection: $selectedEquipment)
            } header: {
                Text("onboardingEquipment", bundle: .module)
            } footer: {
                Text("onboardingEquipmentDefaultNote", bundle: .module)
            }
        }
    }

    // MARK: - Diet (optional, O-4)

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
                ExclusionToggles(selection: $exclusions)
            } header: {
                Text("onboardingExclusions", bundle: .module)
            }
        }
    }

    // MARK: - Injuries (optional, O-4)

    private var injuryStep: some View {
        Form {
            Section {
                Text("selectInjuries", bundle: .module)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                InjuryToggles(selection: $injuries, language: language)
            } header: {
                Text("onboardingInjuries", bundle: .module)
            }
        }
    }

    // MARK: - Summary (O-5, O-8)

    private var targets: NutritionTargets {
        SetupEngine.calculateTargets(
            sex: sex, weightKg: weightKg, heightCm: heightCm,
            ageYears: ageYears, goal: goal, activityLevel: activityLevel,
            dietType: dietType
        )
    }

    private var summaryStep: some View {
        let targets = targets
        let week = OnboardingWeekPlan(trainingDays: trainingDays, sessionMinutes: sessionMinutes, mealCount: mealCount)
        return Form {
            // Only the areas the person tracks (L14).
            if tracked.meals {
                Section {
                    PlanDayCard(kcal: Int(targets.calorieTarget), proteinG: Int(targets.proteinG))
                        .frame(maxWidth: .infinity)
                }
            }
            Section {
                PlanWeekCard(week: week, areas: tracked)
                    .frame(maxWidth: .infinity)
            } header: {
                Text("yourWeek", bundle: .module)
            }
            Section {
                DisclosureGroup {
                    LabeledContent(String(localized: "onboardingBMR", bundle: .module), value: "\(Int(targets.bmr)) \(String(localized: "kcal", bundle: .module))")
                    LabeledContent(String(localized: "onboardingTDEE", bundle: .module), value: "\(Int(targets.tdee)) \(String(localized: "kcal", bundle: .module))")
                    LabeledContent(String(localized: "calorieTarget", bundle: .module), value: "\(Int(targets.calorieTarget)) \(String(localized: "kcal", bundle: .module))")
                    LabeledContent(String(localized: "protein", bundle: .module), value: gramsValue(Int(targets.proteinG)))
                    LabeledContent(String(localized: "fat", bundle: .module), value: gramsValue(Int(targets.fatG)))
                    LabeledContent(String(localized: "carbs", bundle: .module), value: gramsValue(Int(targets.carbsG)))
                    Text("howWeCalculatedExplanation", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    LabeledContent(String(localized: "onboardingSummarySex", bundle: .module), value: sexLabel(sex))
                    LabeledContent(String(localized: "onboardingSummaryAge", bundle: .module), value: "\(ageYears)")
                    LabeledContent(String(localized: "onboardingSummaryHeight", bundle: .module), value: "\(heightCm) \(String(localized: "heightUnit", bundle: .module))")
                    LabeledContent(String(localized: "onboardingSummaryWeight", bundle: .module), value: String(format: "%.1f \(String(localized: "kg", bundle: .module))", weightKg))
                } label: {
                    Text("howWeCalculated", bundle: .module)
                }
                .accessibilityIdentifier("onboarding.howWeCalculated")
            }
            Section {
                Toggle(String(localized: "generateSchedule", bundle: .module), isOn: $generateSchedule)
            } footer: {
                // Not medical advice, on the screen that gives the numbers (O-8).
                Text("notMedicalAdvice", bundle: .module)
                    .accessibilityIdentifier("onboarding.notMedicalAdvice")
            }
        }
    }

    // MARK: - Reminder soft-ask (O-6)

    private var remindersStep: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("remindersAskTitle", bundle: .module)
                .font(.title2.bold())
            Text("remindersAskBody", bundle: .module)
                .foregroundStyle(.secondary)
            ExampleReminderCard(minutes: sessionMinutes, kind: OnboardingAreas.exampleReminder(tracked))
            Spacer()
            if isSaving {
                HStack {
                    ProgressView()
                    Text("settingUpPlan", bundle: .module)
                        .foregroundStyle(.secondary)
                }
            }
            Button { Task { await save(askForReminders: true) } } label: {
                Text("allowReminders", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isSaving || !weightValid)
            .accessibilityIdentifier("onboarding.allowReminders")
            Button { Task { await save(askForReminders: false) } } label: {
                Text("notNow", bundle: .module)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderless)
            .disabled(isSaving || !weightValid)
            .accessibilityIdentifier("onboarding.notNow")
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Save

    private func save(askForReminders: Bool) async {
        isSaving = true
        defer { isSaving = false }
        SetupFlags.applyLanguage(language)
        UserDefaults.standard.set(generateSchedule, forKey: SetupFlags.wantsScheduleKey)
        // Setup builds the templates from this as soon as the profile exists (W-1).
        Preferences().sessionLengthMinutes = sessionMinutes
        // What to show (L14): setup plans only these areas; the app hides the rest.
        if showsAreaChoices { Preferences().areaChoices = areas }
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
        // Only after the soft-ask said yes (O-6), and before the plan exists:
        // reminders are scheduled as soon as setup finishes, and requests added
        // without permission are dropped (NTF-3).
        #if canImport(UserNotifications)
        if askForReminders {
            _ = try? await NotificationScheduler().requestPermission()
        }
        #endif
        SetupFlags.setPlanRevealPending(true)
        do {
            try await profileStore.save(profile)
            dismiss()
        } catch {
            SetupFlags.setPlanRevealPending(false)
            Log.setup.error("profile save failed: \(error.localizedDescription, privacy: .public)")
            saveError = error.localizedDescription
        }
    }
}

// MARK: - Plain-language plan cards (O-5, reused by the plan reveal)

/// "Your day: 2,100 kcal, 140 g protein" — the numbers that matter, no jargon.
struct PlanDayCard: View {
    let kcal: Int
    let proteinG: Int

    var body: some View {
        VStack(spacing: 6) {
            Text("yourDayHeader", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("yourDayTargets \(kcal.formatted()) \(proteinG.formatted())", bundle: .module)
                .font(.title3.bold())
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan.day")
    }
}

/// The week at a glance: workout days, minutes, meals and sleep.
struct PlanWeekCard: View {
    let week: OnboardingWeekPlan
    var sleepHours = Int(Preferences.defaultSleepGoalHours)
    /// Lines only for tracked areas (L14).
    var areas: AreaChoices = .allOn

    var body: some View {
        VStack(spacing: 10) {
            if areas.workouts {
                WeekdayStrip(highlighted: Set(week.workoutWeekdays))
                Text("\(week.workoutsPerWeek) workouts a week", bundle: .module)
                    .font(.headline)
                Text("sessionMinutesPerWorkout \(week.sessionMinutes)", bundle: .module)
                    .foregroundStyle(.secondary)
            }
            if areas.meals {
                if let meals = week.mealsPerDay {
                    Text("\(meals) meals a day", bundle: .module)
                        .foregroundStyle(.secondary)
                } else {
                    Text("if168", bundle: .module)
                        .foregroundStyle(.secondary)
                }
            }
            if areas.sleep {
                Text("\(sleepHours) hours of sleep a night", bundle: .module)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan.week")
    }
}

/// Seven day initials, Sunday first; workout days filled.
struct WeekdayStrip: View {
    let highlighted: Set<Int>
    @Environment(\.locale) private var locale

    private var symbols: [String] {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        return cal.veryShortWeekdaySymbols
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { index, symbol in
                let on = highlighted.contains(index + 1)
                Text(symbol)
                    .font(.caption.bold())
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(on ? Color.accentColor : Color.secondary.opacity(0.15)))
                    .foregroundStyle(on ? Color.white : Color.secondary)
            }
        }
        .accessibilityHidden(true)
    }
}

/// What a reminder looks like, so "allow" is an informed yes (O-6).
struct ExampleReminderCard: View {
    let minutes: Int
    /// The area the sample is about: the first one the person tracks (L14).
    var kind: EventType = .workout

    private var icon: String {
        switch kind {
        case .workout: "figure.strengthtraining.traditional"
        case .meal: "fork.knife"
        case .sleep: "moon.zzz.fill"
        }
    }

    private var sample: Text {
        switch kind {
        case .workout: Text("exampleWorkoutReminder \(minutes)", bundle: .module)
        case .meal: Text("exampleMealReminder", bundle: .module)
        case .sleep: Text("exampleSleepReminder", bundle: .module)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 2) {
                Text("wellnessX", bundle: .module)
                    .font(.footnote.bold())
                sample
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(.thinMaterial))
        .accessibilityElement(children: .combine)
    }
}
