import StoreKit
import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

public struct WorkoutSessionScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.restNotificationScheduler) private var restScheduler
    @Environment(\.proFeatures) private var proFeatures
    @Environment(\.ratingPrompts) private var ratingPrompts
    @Environment(\.requestReview) private var requestReview

    let sessionId: String

    @State private var session: WorkoutSession?
    @State private var isReady = false
    @State private var template: WorkoutTemplate?
    @State private var templateExercises: [TemplateExercise] = []
    /// Exercises added during the session that have no logged set yet (WO-2).
    @State private var addedExercises: [TemplateExercise] = []
    @State private var extraSets: [String: Int] = [:]
    @State private var showExercisePicker = false
    @Environment(HealthFeatureStore.self) private var health
    @State private var showFinishConfirm = false
    /// The personal-best share card being previewed (L12).
    @State private var sharing: ShareCardPresentation?
    @State private var currentExerciseIndex = 0

    // Actual reps / weight for the set about to be logged (WO-1).
    @State private var draftReps = 10
    @State private var draftWeight: Double = 0
    /// Every stored session, loaded once: the source for "last time" and the
    /// next-weight hint.
    @State private var history: [WorkoutSession] = []
    @State private var isLogging = false
    @State private var editingSet: SetEntry?
    /// The exercise being swapped for a similar one (W-3).
    @State private var swapping: Exercise?
    /// Every exercise of the workout with its progress, to jump to any of them.
    @State private var showOverview = false
    /// The current exercise's form cue shown in full rather than two lines.
    @State private var notesExpanded = false
    private let swapStore = SessionSwapStore()
    /// W-7 smart progression (Pro): the deload in force for this session, and what
    /// changed in the plan since this template's last session.
    private let progressionStore = SmartProgressionStore()
    @State private var deload: SmartProgression.Deload?
    @State private var planChanges: [SmartProgression.Change] = []

    // Rest timer: an absolute end date, not a tick counter (WO-3).
    @State private var restTimer: RestTimer?
    @State private var restExerciseName = ""
    @State private var restAlert = RestAlert()

    private let prefs = Preferences()

    public init(sessionId: String) {
        self.sessionId = sessionId
    }

    public var body: some View {
        Group {
            if let session, isReady {
                if session.isCompleted {
                    completedView(session)
                } else {
                    activeView(session)
                }
            } else {
                ProgressView {
                    Text("loading", bundle: .module)
                }
            }
        }
        .navigationTitle(Text(template?.name ?? String(localized: "workout", bundle: .module)))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(session?.endedAt == nil)
        #endif
        .toolbar {
            if session?.endedAt == nil {
                ToolbarItem(placement: .confirmationAction) {
                    Button { requestFinish() } label: {
                        Image(systemName: "stop.fill")
                    }
                    .accessibilityLabel(Text("a11yFinishWorkout", bundle: .module))
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showExercisePicker = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("addExercise", bundle: .module))
                }
            }
        }
        .confirmationDialog(String(localized: "finishWorkoutQuestion", bundle: .module), isPresented: $showFinishConfirm) {
            Button(String(localized: "completeWorkout", bundle: .module)) { finishWorkout() }
            Button(String(localized: "cancel", bundle: .module), role: .cancel) {}
        }
        .sheet(item: $sharing) { item in
            NavigationStack { ShareCardSheet(card: item.card) }
        }
        .sheet(isPresented: $showExercisePicker) {
            NavigationStack {
                ExercisePickerSheet { added in
                    addedExercises.append(added)
                    // Jump to the newly added exercise.
                    if let s = session {
                        let ids = orderedExerciseIds(s)
                        if let idx = ids.firstIndex(of: added.exerciseId) { currentExerciseIndex = idx }
                    }
                }
            }
        }
        .sheet(item: $swapping) { original in
            NavigationStack {
                ExerciseSwapSheet(
                    original: original,
                    excluding: session.map { Set(orderedExerciseIds($0)) } ?? [],
                    offersPlanChange: template != nil && isPlanRow(original.id)
                ) { replacement, alsoInPlan in
                    Task { await swap(original, for: replacement, alsoInPlan: alsoInPlan) }
                }
            }
        }
        .sheet(isPresented: $showOverview) {
            if let session {
                NavigationStack {
                    exerciseOverview(session)
                }
                .presentationDetents([.medium, .large])
            }
        }
        .sheet(item: $editingSet) { entry in
            SetEditSheet(
                entry: entry,
                unit: workoutStore.exercise(byId: entry.exerciseId)?.unit ?? "kg",
                onSave: { updated in
                    Task {
                        await workoutStore.perform("updateSet") { try await workoutStore.updateSet(updated) }
                        await refreshSession()
                    }
                },
                onDelete: { removed in
                    Task {
                        await workoutStore.perform("deleteSet") { try await workoutStore.deleteSet(id: removed.id) }
                        await refreshSession()
                    }
                }
            )
        }
        .alert(
            Text("error", bundle: .module),
            isPresented: Binding(
                get: { workoutStore.lastError != nil },
                set: { if !$0 { workoutStore.clearError() } }
            )
        ) {
            Button(String(localized: "ok", bundle: .module)) { workoutStore.clearError() }
        } message: {
            Text("errorSavingWorkout", bundle: .module)
        }
        .task {
            await workoutStore.loadExercises()
            session = await workoutStore.session(byId: sessionId)
            if let tId = session?.templateId {
                template = workoutStore.templates.first { $0.id == tId }
                let rows = template?.exercises.sorted { $0.orderIndex < $1.orderIndex } ?? []
                // This session's swaps (W-3) survive leaving and resuming it.
                templateExercises = ExerciseSwap.applying(
                    swapStore.swaps(forSession: sessionId), to: rows,
                    exerciseById: { workoutStore.exercise(byId: $0) }, profile: profileStore.profile)
            }
            await loadSmartProgression()
            if let session { currentExerciseIndex = resumeIndex(session) }
            isReady = true
        }
        // "Last time" for just this workout's exercises; reloads when one is added.
        .task(id: historyKey) {
            guard !historyKey.isEmpty else { return }
            history = await workoutStore.history(forExercises: historyKey)
        }
        // Wakes at the rest end date; a re-created view or tab switch can't freeze it.
        .task(id: restTimer?.endDate) {
            // One place mirrors the rest into the store, so start, ±adjust, skip
            // and finish all reach the Live Activity countdown (WID-2).
            guard let end = restTimer?.endDate else {
                restAlert.cancelEnd(using: restScheduler)
                workoutStore.restEnded()
                return
            }
            workoutStore.restStarted(endDate: end, exerciseName: restExerciseName)
            restAlert.scheduleEnd(
                at: end, soundEnabled: RestAlert.Settings.current(prefs: prefs).soundEnabled, using: restScheduler)
            let wait = end.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled else { return }
            finishRestIfDue(alert: true)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { finishRestIfDue(alert: false) }
        }
        .onChange(of: workoutStore.activeSession) { _, newSession in
            if let newSession, newSession.id == sessionId {
                self.session = newSession
            }
        }
    }

    // MARK: - Active Workout

    @ViewBuilder
    private func activeView(_ session: WorkoutSession) -> some View {
        let exerciseIds = orderedExerciseIds(session)
        let safeIndex = min(currentExerciseIndex, max(exerciseIds.count - 1, 0))
        let currentExerciseId = exerciseIds.isEmpty ? nil : exerciseIds[safeIndex]
        let currentExercise = currentExerciseId.flatMap { workoutStore.exercise(byId: $0) }
        let completedCount = currentExerciseId.map { id in session.sets.filter { $0.exerciseId == id }.count } ?? 0
        let draftKey = "\(currentExerciseId ?? "")#\(completedCount)"

        VStack(spacing: 0) {
            statsHeader(session, exerciseCount: exerciseIds.count)

            if !exerciseIds.isEmpty {
                progressSection(session, exerciseIds: exerciseIds, currentIndex: safeIndex)
            }

            // W-7: why this session is lighter / what the plan changed — before the first set.
            if let deload {
                DeloadBanner(deload: deload)
            } else if !planChanges.isEmpty, session.sets.isEmpty {
                PlanAdjustedCard(changes: planChanges) { withAnimation { planChanges = [] } }
            }

            if let exercise = currentExercise {
                exerciseContent(
                    session: session,
                    exercise: exercise,
                    plan: plan(for: exercise.id),
                    exerciseIds: exerciseIds,
                    currentIndex: safeIndex,
                    canSwap: completedCount == 0
                )
            } else if currentExerciseId != nil {
                missingExerciseState(exerciseIds: exerciseIds, currentIndex: safeIndex)
            } else {
                emptyState
            }
        }
        .onChange(of: draftKey, initial: true) {
            syncDraft(session: session, exerciseId: currentExerciseId)
        }
        .onChange(of: currentExerciseId) { notesExpanded = false }
        // History arrives after the first sync: refill from last time once it has.
        .onChange(of: history.count) {
            syncDraft(session: session, exerciseId: currentExerciseId)
        }
    }

    // MARK: - Stats Header

    @ViewBuilder
    private func statsHeader(_ session: WorkoutSession, exerciseCount: Int) -> some View {
        HStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let elapsed = Int(max(context.date.timeIntervalSince(session.startedAt), 0))
                statColumn(
                    icon: "timer",
                    value: formatDuration(elapsed),
                    label: String(localized: "duration", bundle: .module)
                )
            }
            Divider().frame(height: 40)
            statColumn(
                icon: "fitness.timer.gauge",
                value: "\(session.sets.count)",
                label: String(localized: "sets", bundle: .module)
            )
            Divider().frame(height: 40)
            statColumn(
                icon: "list.bullet",
                value: "\(exerciseCount)",
                label: String(localized: "exercises", bundle: .module)
            )
        }
        .padding(.vertical, 16)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private func statColumn(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(Color.accentColor)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Progress

    @ViewBuilder
    private func progressSection(_ session: WorkoutSession, exerciseIds: [String], currentIndex: Int) -> some View {
        // Rest rows and surplus sets never count, so the bar can reach 100% (WO-10).
        let progress = progressFraction(session, exerciseIds: exerciseIds)

        VStack(spacing: 6) {
            ProgressView(value: min(progress, 1.0))
                .tint(Color.accentColor)

            Button {
                showOverview = true
            } label: {
                Label(String(format: String(localized: "exerciseXOfY", bundle: .module), currentIndex + 1, exerciseIds.count),
                      systemImage: "list.bullet")
                    .font(.caption.weight(.medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityHint(Text("a11yShowAllExercises", bundle: .module))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    // MARK: - Exercise Content

    @ViewBuilder
    private func exerciseContent(
        session: WorkoutSession,
        exercise: Exercise,
        plan: TemplateExercise?,
        exerciseIds: [String],
        currentIndex: Int,
        canSwap: Bool
    ) -> some View {
        let completedSets = session.sets
            .filter { $0.exerciseId == exercise.id }
            .sorted { $0.orderIndex < $1.orderIndex }
        let targetSets = targetSets(for: exercise.id, in: session)
        let isExerciseComplete = completedSets.count >= targetSets
        let isResting = restTimer != nil

        ScrollView {
            VStack(spacing: 0) {
                if !isResting {
                    exerciseHeader(
                        exercise: exercise,
                        exerciseIds: exerciseIds,
                        currentIndex: currentIndex,
                        canSwap: canSwap
                    )
                }

                if let timer = restTimer {
                    restTimerView(timer)
                } else if isExerciseComplete {
                    exerciseCompleteCard(
                        completedCount: completedSets.count, exerciseId: exercise.id,
                        nextName: nextUnfinishedName(session, exerciseIds: exerciseIds, after: currentIndex))
                } else {
                    currentSetDisplay(
                        exercise: exercise,
                        completedCount: completedSets.count,
                        targetSets: targetSets
                    )
                }

                if !completedSets.isEmpty && !isResting {
                    completedSetsChips(sets: completedSets, exercise: exercise)
                }
            }
        }

        Spacer(minLength: 0)

        actionButton(
            exercise: exercise,
            plan: plan,
            completedSets: completedSets,
            isExerciseComplete: isExerciseComplete,
            isResting: isResting,
            exerciseIds: exerciseIds,
            currentIndex: currentIndex
        )
    }

    // MARK: Exercise Header Card

    @ViewBuilder
    private func exerciseHeader(
        exercise: Exercise, exerciseIds: [String], currentIndex: Int, canSwap: Bool
    ) -> some View {
        // ‹ name › — the exercise centered between its previous / next buttons.
        HStack {
            previousButton(currentIndex: currentIndex)
            VStack(spacing: 4) {
                Text(exercise.name)
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                if let muscle = exercise.primaryMuscle {
                    Text(muscleLabel(muscle))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                // The catalog's form cue ("pull to your lower chest…"): two lines, tap for all.
                if let notes = exercise.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(notesExpanded ? nil : 2)
                        .onTapGesture { withAnimation { notesExpanded.toggle() } }
                        .accessibilityLabel(Text("a11yHowToDoIt", bundle: .module))
                        .accessibilityValue(Text(notes))
                        .accessibilityAddTraits(.isButton)
                }
                // W-3: machine taken? Swap before the first set is logged.
                if canSwap {
                    Button {
                        stopRestTimer()
                        swapping = exercise
                    } label: {
                        Label(String(localized: "swapExercise", bundle: .module), systemImage: "arrow.triangle.swap")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity)
            nextButton(exerciseIds: exerciseIds, currentIndex: currentIndex)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(.ultraThinMaterial)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func navigationButtons(exerciseIds: [String], currentIndex: Int) -> some View {
        HStack(spacing: 4) {
            previousButton(currentIndex: currentIndex)
            nextButton(exerciseIds: exerciseIds, currentIndex: currentIndex)
        }
    }

    private func previousButton(currentIndex: Int) -> some View {
        Button {
            stopRestTimer()
            withAnimation { currentExerciseIndex = max(currentIndex - 1, 0) }
        } label: {
            Image(systemName: "chevron.backward")
                .font(.body.bold())
        }
        .disabled(currentIndex == 0)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityLabel(Text("a11yPreviousExercise", bundle: .module))
    }

    private func nextButton(exerciseIds: [String], currentIndex: Int) -> some View {
        Button {
            stopRestTimer()
            withAnimation { currentExerciseIndex = min(currentIndex + 1, exerciseIds.count - 1) }
        } label: {
            Image(systemName: "chevron.forward")
                .font(.body.bold())
        }
        .disabled(currentIndex >= exerciseIds.count - 1)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityLabel(Text("nextExercise", bundle: .module))
    }

    // MARK: Current Set Display (editable reps + weight)

    @ViewBuilder
    private func currentSetDisplay(
        exercise: Exercise,
        completedCount: Int,
        targetSets: Int
    ) -> some View {
        let showsWeight = ExerciseUnit(legacy: exercise.unit)?.isLoaded ?? true

        VStack(spacing: 8) {
            Text(String(format: String(localized: "setXOfY", bundle: .module), completedCount + 1, targetSets))
                .font(.caption.weight(.semibold))
                .tracking(1.5)
                .foregroundStyle(.secondary)

            lastTimeHint(exercise: exercise, setIndex: completedCount, showsWeight: showsWeight)
            if startsLight(exercise) {
                startLightHint
            } else if completedCount == 0, showsWeight, isBigLift(exercise) {
                warmUpHint(exercise: exercise)
            }

            Text("\(draftReps)")
                .font(.system(size: 80, weight: .bold, design: .rounded))
                .foregroundStyle(Color.accentColor)
                .contentTransition(.numericText())

            Text(String(localized: "reps", bundle: .module).uppercased())
                .font(.subheadline.weight(.medium))
                .tracking(2)
                .foregroundStyle(.secondary)

            Stepper(value: $draftReps, in: 1...500) {
                Text("reps", bundle: .module)
            }
            .labelsHidden()
            .accessibilityLabel(Text("reps", bundle: .module))
            .accessibilityValue(Text("\(draftReps)"))

            if showsWeight {
                HStack(spacing: 8) {
                    Text("weight", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    // One-tap steps for a sweaty thumb; the field stays for any other value.
                    Button {
                        draftWeight = max(draftWeight - LastPerformance.defaultIncrementKg, 0)
                    } label: {
                        Image(systemName: "minus.circle.fill").font(.title2)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(draftWeight > 0 ? Color.accentColor : .secondary)
                    .disabled(draftWeight <= 0)
                    .accessibilityLabel(Text("a11yDecreaseWeight", bundle: .module))
                    TextField("0", value: $draftWeight, format: .number)
                        .font(.title3.bold().monospacedDigit())
                        .multilineTextAlignment(.center)
                        .frame(width: 90)
                        .textFieldStyle(.roundedBorder)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    Text(weightUnitLabel(exercise.unit))
                        .font(.title3.bold())
                    Button {
                        draftWeight += LastPerformance.defaultIncrementKg
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel(Text("a11yIncreaseWeight", bundle: .module))
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    // MARK: Last time

    @ViewBuilder
    private func lastTimeHint(exercise: Exercise, setIndex: Int, showsWeight: Bool) -> some View {
        let previous = previousSets(exercise.id)
        if let last = LastPerformance.comparable(previous, at: setIndex) {
            VStack(spacing: 2) {
                Text(String(format: String(localized: "lastTimeSet", bundle: .module),
                            setSummary(last, unit: exercise.unit)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                // With smart progression the plan already carries the next weight.
                if showsWeight, setIndex == 0, !proFeatures.smartProgression,
                   let suggested = suggestedWeight(exercise.id, previous: previous),
                   let lastTop = previous.compactMap(\.weight).max(), suggested > lastTop {
                    Text(String(format: String(localized: "tryWeightToday", bundle: .module),
                                "\(formatWeight(suggested)) \(weightUnitLabel(exercise.unit))"))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Two lighter ramp sets before the first working set of a loaded big lift
    /// (the session length already counts them); follows the weight field.
    @ViewBuilder
    private func warmUpHint(exercise: Exercise) -> some View {
        let unit = weightUnitLabel(exercise.unit)
        let ramp = WarmUp.weights(forWorkingWeight: draftWeight).map { "\(formatWeight($0)) \(unit)" }
        if ramp.count == 1 {
            Text(String(format: String(localized: "warmUpHint", bundle: .module), ramp[0]))
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if ramp.count >= 2 {
            Text(String(format: String(localized: "warmUpHintTwo", bundle: .module), ramp[0], ramp[1]))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }

    private func isBigLift(_ exercise: Exercise) -> Bool {
        exercise.mechanicOrDefault == .compound && exercise.pattern != .coreBrace
    }

    /// W-2: shown instead of a weight number on a beginner's first time.
    private var startLightHint: some View {
        VStack(spacing: 2) {
            Text("startLightTitle", bundle: .module)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text("startLightDetail", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    private func startsLight(_ exercise: Exercise) -> Bool {
        LastPerformance.startsLight(
            experience: profileStore.profile?.trainingExperience,
            isLoaded: ExerciseUnit(legacy: exercise.unit)?.isLoaded ?? true,
            previous: previousSets(exercise.id),
            loggedThisSession: session?.sets.filter { $0.exerciseId == exercise.id } ?? []
        )
    }

    private func setSummary(_ set: SetEntry, unit: String) -> String {
        guard let w = set.weight, w > 0 else { return String(localized: "\(set.reps) reps", bundle: .module) }
        return "\(formatWeight(w)) \(weightUnitLabel(unit)) × \(set.reps)"
    }

    private func previousSets(_ exerciseId: String) -> [SetEntry] {
        LastPerformance.previousSets(exerciseId: exerciseId, in: history, excludingSessionId: sessionId)
    }

    private func suggestedWeight(_ exerciseId: String, previous: [SetEntry]) -> Double? {
        LastPerformance.suggestedWeight(previous: previous, targetReps: plan(for: exerciseId)?.defaultReps)
    }

    // MARK: Exercise Complete

    @ViewBuilder
    private func exerciseCompleteCard(completedCount: Int, exerciseId: String, nextName: String?) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
            Text(String(localized: "exerciseComplete", bundle: .module))
                .font(.title3.bold())
            Text("\(completedCount) sets completed", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let nextName {
                Text(String(format: String(localized: "upNext", bundle: .module), nextName))
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            Button {
                extraSets[exerciseId, default: 0] += 1
            } label: {
                Label(String(localized: "addSet", bundle: .module), systemImage: "plus")
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }

    // MARK: Deleted exercise (WO-6)

    @ViewBuilder
    private func missingExerciseState(exerciseIds: [String], currentIndex: Int) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "questionmark.circle")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("exerciseDeleted", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            navigationButtons(exerciseIds: exerciseIds, currentIndex: currentIndex)
            Button {
                requestFinish()
            } label: {
                Label(String(localized: "finishWorkout", bundle: .module), systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Rest Timer View

    @ViewBuilder
    private func restTimerView(_ timer: RestTimer) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timer.remainingSeconds(at: context.date)
            let progress = timer.progress(at: context.date)
            let isLow = remaining <= 10

            VStack(spacing: 16) {
                Text(String(localized: "restTimerUppercase", bundle: .module))
                    .font(.caption.weight(.semibold))
                    .tracking(1.5)
                    .foregroundStyle(Color.accentColor.opacity(0.7))

                Text(formatRestTime(remaining))
                    .font(.system(size: 64, weight: .bold, design: .monospaced))
                    .foregroundStyle(isLow ? .red : Color.accentColor)
                    .contentTransition(.numericText())

                ProgressView(value: progress)
                    .tint(isLow ? .red : Color.accentColor)
                    .padding(.horizontal, 40)

                HStack(spacing: 24) {
                    Button {
                        restTimer?.adjust(by: -RestTimer.adjustStepSeconds, at: .now)
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.title2)
                            .foregroundStyle(remaining > RestTimer.adjustStepSeconds ? .orange : .secondary)
                    }
                    .disabled(remaining <= RestTimer.adjustStepSeconds)
                    .accessibilityLabel(Text("a11yRemoveRestSeconds", bundle: .module))

                    Text("-15")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("+15")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)

                    Button {
                        restTimer?.adjust(by: RestTimer.adjustStepSeconds, at: .now)
                    } label: {
                        Image(systemName: "plus.circle")
                            .font(.title2)
                            .foregroundStyle(.green)
                    }
                    .accessibilityLabel(Text("a11yAddRestSeconds", bundle: .module))
                }
                .padding(.horizontal, 60)

                if !restExerciseName.isEmpty {
                    Text(restExerciseName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Completed Sets Chips (tap to edit)

    @ViewBuilder
    private func completedSetsChips(sets: [SetEntry], exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "completedSets", bundle: .module))
                .font(.subheadline.weight(.semibold))

            FlowLayout(spacing: 8) {
                ForEach(Array(sets.enumerated()), id: \.element.id) { idx, set in
                    Button {
                        editingSet = set
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.green)
                            // One run of text so the × stays between reps and weight in RTL.
                            Text(verbatim: chipText(index: idx, set: set, unit: exercise.unit))
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.green.opacity(0.1), in: Capsule())
                        .overlay(Capsule().stroke(.green.opacity(0.3), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(Text("editSet", bundle: .module))
                    .contextMenu {
                        Button { editingSet = set } label: {
                            Label(String(localized: "editSet", bundle: .module), systemImage: "pencil")
                        }
                        Divider()
                        Button(role: .destructive) {
                            Task {
                                await workoutStore.perform("deleteSet") { try await workoutStore.deleteSet(id: set.id) }
                                await refreshSession()
                            }
                        } label: {
                            Label(String(localized: "deleteSet", bundle: .module), systemImage: "trash")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(.secondary.opacity(0.08))
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Action Button

    @ViewBuilder
    private func actionButton(
        exercise: Exercise,
        plan: TemplateExercise?,
        completedSets: [SetEntry],
        isExerciseComplete: Bool,
        isResting: Bool,
        exerciseIds: [String],
        currentIndex: Int
    ) -> some View {
        // "Next" goes to the next exercise with sets left — one skipped earlier
        // included — and the workout is done when there is none.
        let nextIndex = session.map { nextUnfinishedIndex($0, exerciseIds: exerciseIds, after: currentIndex) } ?? nil
        let isLast = nextIndex == nil

        Group {
            if isResting {
                actionButtonBody(
                    label: String(localized: "skipRest", bundle: .module),
                    icon: "forward.fill",
                    color: .secondary
                ) {
                    stopRestTimer()
                }
            } else if isExerciseComplete {
                if isLast {
                    actionButtonBody(
                        label: String(localized: "finishWorkout", bundle: .module),
                        icon: "checkmark.circle.fill",
                        color: .orange
                    ) {
                        requestFinish()
                    }
                } else {
                    actionButtonBody(
                        label: String(localized: "nextExercise", bundle: .module),
                        // Directional glyph: mirrors in RTL (RTL-1).
                        icon: "chevron.forward",
                        color: .green
                    ) {
                        // A rest row that follows this exercise in the template
                        // is honoured as a break before the next one.
                        let rest = restAfter(plan)
                        withAnimation { currentExerciseIndex = nextIndex ?? currentIndex + 1 }
                        if let rest { startRestTimer(seconds: rest, exerciseName: exercise.name) }
                    }
                }
            } else {
                actionButtonBody(
                    label: String(format: String(localized: "completeSetNumber", bundle: .module), completedSets.count + 1),
                    icon: "checkmark.circle.fill",
                    color: Color.accentColor
                ) {
                    Task {
                        await completeSet(exercise: exercise, plan: plan, existingSets: completedSets)
                    }
                }
                .disabled(isLogging || draftReps < 1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.1), radius: 10, y: -4)
                .mask(alignment: .top) {
                    VStack(spacing: 0) {
                        RoundedRectangle(cornerRadius: 20)
                            .frame(height: 100)
                        Rectangle()
                    }
                }
        }
    }

    @ViewBuilder
    private func actionButtonBody(label: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
        }
        .buttonStyle(.borderedProminent)
        .tint(color)
        .controlSize(.large)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(String(localized: "addExercisesToGetStarted", bundle: .module))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                showExercisePicker = true
            } label: {
                Label(String(localized: "addExercise", bundle: .module), systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Completed Workout View

    @ViewBuilder
    private func completedView(_ session: WorkoutSession) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.green)
                    Text(String(localized: "workoutComplete", bundle: .module))
                        .font(.title2.bold())
                    if let dur = session.duration {
                        Text(String(localized: "duration", bundle: .module) + ": " + formatDuration(Int(dur)))
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(session.sets.count) sets completed", bundle: .module)
                        .font(.body)
                        .foregroundStyle(.secondary)
                    let recap = SessionRecap.of(session, history: history)
                    if recap.volumeKg > 0 {
                        Text(String(format: String(localized: "totalVolume", bundle: .module),
                                    "\(formatWeight(recap.volumeKg)) \(weightUnitLabel("kg"))"))
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(recap.personalBests, id: \.self) { id in
                        Label {
                            Text(verbatim: "\(String(localized: "newPersonalBest", bundle: .module)) · \(workoutStore.exercise(byId: id)?.name ?? "")")
                        } icon: {
                            Image(systemName: "trophy.fill").foregroundStyle(.yellow)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    // Share the record as a picture (L12): the first one, with its best set.
                    if let id = recap.personalBests.first {
                        Button {
                            sharing = ShareCardPresentation(card: .personalBest(
                                exercise: workoutStore.exercise(byId: id)?.name ?? "",
                                detail: bestSet(of: id, in: session).map(setSummary) ?? ""))
                        } label: {
                            Label { Text("sharePersonalBest", bundle: .module) } icon: {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                    }
                    // The Apple Watch's recording of this session, if it ran one.
                    if let watch = HealthMerge.watchRecording(of: session, in: health.workouts) {
                        HealthWorkoutRow(workout: watch)
                            .padding(12)
                            .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.vertical, 24)

                let groups = groupedSets(session.sets)
                ForEach(groups, id: \.exerciseId) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.exerciseName)
                            .font(.headline)
                        ForEach(Array(group.sets.enumerated()), id: \.element.id) { idx, set in
                            Button {
                                editingSet = set
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.green)
                                    Text(String(format: String(localized: "setNumber", bundle: .module), idx + 1) + ":")
                                        .font(.subheadline.weight(.medium))
                                    // One run of text, so bidi keeps "8 reps × 72.5 kg" in reading
                                    // order in Hebrew (as separate Texts the × drifted to the far end).
                                    Text(verbatim: setSummary(set))
                                        .font(.subheadline)
                                    Spacer()
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(Text("editSet", bundle: .module))
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(.secondary.opacity(0.08))
                    }
                }
            }
            .padding(20)
        }
    }

    // MARK: - Rest Timer Logic

    private func startRestTimer(seconds: Int, exerciseName: String) {
        restExerciseName = exerciseName
        restTimer = RestTimer(startingAt: .now, seconds: seconds)
    }

    private func stopRestTimer() {
        restTimer = nil
    }

    /// Ends the rest once its end date has passed. `alert` is false when the view
    /// simply re-enters the foreground after the rest ended while away.
    /// Finish straight away; the "Finish workout?" dialog is parked (ReleaseScope).
    private func requestFinish() {
        if ReleaseScope.confirmsFinishWorkout {
            showFinishConfirm = true
        } else {
            finishWorkout()
        }
    }

    private func finishWorkout() {
        Task {
            let ok = await workoutStore.perform("endSession") {
                try await workoutStore.endSession(sessionId)
            }
            if ok, proFeatures.smartProgression {
                await workoutStore.applySmartProgression(
                    sessionId: sessionId, profile: profileStore.profile, store: progressionStore)
            }
            guard ok else { return }
            let moment = ratingMoment()
            dismiss()
            // Apple's review sheet after a good workout (L9), once the screen has
            // closed: the workout is over and nothing covers the sheet.
            if let moment, let ratingPrompts {
                try? await Task.sleep(for: .seconds(1))
                if ratingPrompts.claim(moment, isOnboarding: isStillOnboarding(),
                                       isInWorkout: workoutStore.activeSession != nil) {
                    requestReview()
                }
            }
        }
    }

    /// The session's heaviest set of `exerciseId` by estimated one-rep max.
    private func bestSet(of exerciseId: String, in session: WorkoutSession) -> SetEntry? {
        session.sets
            .filter { $0.exerciseId == exerciseId && ($0.weight ?? 0) > 0 && $0.reps > 0 }
            .max { estimatedOneRepMax($0.weight ?? 0, reps: $0.reps) < estimatedOneRepMax($1.weight ?? 0, reps: $1.reps) }
    }

    /// A personal best, or the session that met the week's training-days goal.
    private func ratingMoment() -> RatingPrompt.Moment? {
        guard let session else { return nil }
        let recap = SessionRecap.of(session, history: history)
        return RatingPrompt.workoutMoment(
            recap: recap,
            // The 20 most recent sessions cover any week; `history` holds only this
            // workout's exercises.
            completedThisWeek: RatingPrompt.completedInWeek(of: session, sessions: workoutStore.recentSessions),
            weeklyGoal: profileStore.profile?.trainingDaysPerWeek ?? 0)
    }

    private func finishRestIfDue(alert: Bool) {
        guard let timer = restTimer, timer.isFinished(at: .now) else { return }
        restTimer = nil
        if alert {
            // The scheduled request covers the background case; in the
            // foreground, beep in-app and drop the now-redundant request.
            restAlert.cancelEnd(using: restScheduler)
            restAlert.fire(.current(prefs: prefs), notify: false, using: restScheduler)
        }
    }

    // MARK: - Overview

    /// Every exercise in order with its sets done; tapping one goes there — for
    /// a taken machine, do another first and come back.
    @ViewBuilder
    private func exerciseOverview(_ session: WorkoutSession) -> some View {
        let ids = orderedExerciseIds(session)
        List {
            Section {
                ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                    let done = session.sets.filter { $0.exerciseId == id }.count
                    let target = targetSets(for: id, in: session)
                    Button {
                        stopRestTimer()
                        currentExerciseIndex = index
                        showOverview = false
                    } label: {
                        HStack {
                            Image(systemName: done >= target ? "checkmark.circle.fill"
                                  : index == currentExerciseIndex ? "play.circle.fill" : "circle")
                                .foregroundStyle(done >= target ? .green
                                                 : index == currentExerciseIndex ? Color.accentColor : .secondary)
                            Text(workoutStore.exercise(byId: id)?.name
                                 ?? String(localized: "unknownExercise", bundle: .module))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(String(format: String(localized: "setsDoneOfTarget", bundle: .module), done, target))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("sessionOverviewFooter", bundle: .module)
            }
        }
        .navigationTitle(Text("sessionOverviewTitle", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { showOverview = false } label: { Text("done", bundle: .module) }
            }
        }
    }

    /// The position of the next exercise after `index` that still has sets to
    /// do, wrapping round to one skipped earlier; nil when everything is done.
    private func nextUnfinishedIndex(_ session: WorkoutSession, exerciseIds: [String], after index: Int) -> Int? {
        guard !exerciseIds.isEmpty else { return nil }
        let count = exerciseIds.count
        return (1..<max(count, 1)).lazy
            .map { (index + $0) % count }
            .first { i in
                let id = exerciseIds[i]
                return session.sets.filter { $0.exerciseId == id }.count < targetSets(for: id, in: session)
            }
    }

    private func nextUnfinishedName(_ session: WorkoutSession, exerciseIds: [String], after index: Int) -> String? {
        nextUnfinishedIndex(session, exerciseIds: exerciseIds, after: index)
            .flatMap { workoutStore.exercise(byId: exerciseIds[$0])?.name }
    }

    // MARK: - Swap (W-3)

    /// Whether `exerciseId` is one of the template's own rows (not one added today).
    private func isPlanRow(_ exerciseId: String) -> Bool {
        templateExercises.contains { !$0.isRest && $0.exerciseId == exerciseId }
    }

    /// Puts `replacement` in `original`'s place for this session, keeping sets,
    /// reps and rest; with `alsoInPlan`, in the stored template too.
    private func swap(_ original: Exercise, for replacement: Exercise, alsoInPlan: Bool) async {
        let profile = profileStore.profile
        if let i = templateExercises.firstIndex(where: { !$0.isRest && $0.exerciseId == original.id }) {
            let row = templateExercises[i]
            templateExercises[i] = ExerciseSwap.swapped(row, to: replacement, profile: profile)
            swapStore.record(sessionId: sessionId, originalId: original.id, replacementId: replacement.id)
            if alsoInPlan, var stored = workoutStore.templates.first(where: { $0.id == template?.id }),
               let j = stored.exercises.firstIndex(where: { $0.id == row.id }) {
                stored.exercises[j] = ExerciseSwap.swapped(stored.exercises[j], to: replacement, profile: profile)
                // Edited by the user now, as the template editor marks it on save.
                stored.origin = .user
                let ok = await workoutStore.perform("swapInTemplate") { try await workoutStore.updateTemplate(stored) }
                if ok { template = workoutStore.templates.first { $0.id == stored.id } ?? stored }
            }
        } else if let i = addedExercises.firstIndex(where: { $0.exerciseId == original.id }) {
            addedExercises[i] = ExerciseSwap.swapped(addedExercises[i], to: replacement, profile: profile)
        }
    }

    // MARK: - Plan helpers

    private func plan(for exerciseId: String) -> TemplateExercise? {
        templateExercises.first { !$0.isRest && $0.exerciseId == exerciseId }
            ?? addedExercises.first { $0.exerciseId == exerciseId }
    }

    private func targetSets(for exerciseId: String, in session: WorkoutSession) -> Int {
        let planned = plan(for: exerciseId)?.defaultSets ?? 3
        // A deload week (W-7) does ~60% of the plan's sets; added exercises are the user's own.
        let isPlanRow = templateExercises.contains { !$0.isRest && $0.exerciseId == exerciseId }
        let base = deload != nil && isPlanRow ? SmartProgression.deloadSets(planned) : planned
        let done = session.sets.filter { $0.exerciseId == exerciseId }.count
        return max(base + (extraSets[exerciseId] ?? 0), done)
    }

    private func progressFraction(_ session: WorkoutSession, exerciseIds: [String]) -> Double {
        var target = 0
        var done = 0
        for id in exerciseIds {
            let t = targetSets(for: id, in: session)
            target += t
            done += min(session.sets.filter { $0.exerciseId == id }.count, t)
        }
        return target > 0 ? Double(done) / Double(target) : 0
    }

    private func restAfter(_ te: TemplateExercise?) -> Int? {
        guard let te,
              let idx = templateExercises.firstIndex(where: { $0.id == te.id }),
              idx + 1 < templateExercises.count,
              templateExercises[idx + 1].isRest else { return nil }
        let seconds = templateExercises[idx + 1].defaultRestSeconds ?? 0
        return seconds > 0 ? seconds : nil
    }

    /// Resuming lands on the first exercise that still has sets to do (WO-9).
    private func resumeIndex(_ session: WorkoutSession) -> Int {
        let ids = orderedExerciseIds(session)
        for (i, id) in ids.enumerated()
        where session.sets.filter({ $0.exerciseId == id }).count < targetSets(for: id, in: session) {
            return i
        }
        return max(ids.count - 1, 0)
    }

    private func syncDraft(session: WorkoutSession, exerciseId: String?) {
        guard let exerciseId else { return }
        let last = session.sets
            .filter { $0.exerciseId == exerciseId }
            .max { $0.orderIndex < $1.orderIndex }
        let p = plan(for: exerciseId)
        // First set of the exercise: start from last time, with the next-weight
        // step when every rep was hit; later sets repeat the set just done.
        let previous = previousSets(exerciseId)
        let fromLastTime = LastPerformance.comparable(previous, at: 0)
        draftReps = last?.reps ?? p?.defaultReps ?? fromLastTime?.reps ?? 10
        let startLight = workoutStore.exercise(byId: exerciseId).map(startsLight) ?? false
        draftWeight = LastPerformance.draftWeight(
            lastThisSession: last, previous: previous, targetReps: p?.defaultReps,
            planWeight: p?.defaultWeight, startLight: startLight,
            planFirst: proFeatures.smartProgression
        )
    }

    // MARK: - Smart progression (W-7)

    /// The deload for this session and the plan's latest changes, shown only while
    /// the feature is on, for a training template, and only when those changes came
    /// from this template's most recent session.
    private func loadSmartProgression() async {
        guard proFeatures.smartProgression, let session, let template, !template.isPhysio else { return }
        deload = await workoutStore.smartDeload(
            at: session.startedAt, excludingSessionId: session.id, store: progressionStore)
        let changes = progressionStore.load().latestChanges(templateId: template.id, excludingSessionId: session.id)
        let lastOfTemplate = workoutStore.recentSessions
            .filter { $0.templateId == template.id && $0.id != session.id && $0.isCompleted }
            .max { $0.startedAt < $1.startedAt }
        planChanges = changes.first?.sessionId == lastOfTemplate?.id ? changes : []
    }

    // MARK: - Helpers

    private func refreshSession() async {
        session = await workoutStore.session(byId: sessionId)
    }

    private func completeSet(
        exercise: Exercise,
        plan: TemplateExercise?,
        existingSets: [SetEntry]
    ) async {
        guard !isLogging else { return }
        isLogging = true
        defer { isLogging = false }

        // Rest: the plan's own rest first, then the user's default-rest preference.
        let restSec = existingSets.last?.restSeconds ?? plan?.defaultRestSeconds ?? prefs.defaultRestTimeSeconds
        let showsWeight = ExerciseUnit(legacy: exercise.unit)?.isLoaded ?? true
        let entry = SetEntry(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseId: exercise.id,
            orderIndex: (session?.sets.map(\.orderIndex).max() ?? -1) + 1,
            reps: draftReps,
            weight: showsWeight && draftWeight > 0 ? draftWeight : nil,
            restSeconds: restSec
        )
        let ok = await workoutStore.perform("addSet") { try await workoutStore.addSet(entry) }
        guard ok else { return }
        await refreshSession()

        let newCount = existingSets.count + 1
        if let s = session, newCount < targetSets(for: exercise.id, in: s), restSec > 0 {
            startRestTimer(seconds: restSec, exerciseName: exercise.name)
        }
    }

    private var historyKey: Set<String> {
        guard let session else { return [] }
        return Set(orderedExerciseIds(session))
    }

    private func orderedExerciseIds(_ session: WorkoutSession) -> [String] {
        let fromTemplate = templateExercises.filter { !$0.isRest }.map(\.exerciseId)
        let fromAdded = addedExercises.map(\.exerciseId)
        let fromSets = session.sets
            .sorted { $0.orderIndex < $1.orderIndex }
            .map(\.exerciseId)
        var seen = Set<String>()
        var result: [String] = []
        for id in fromTemplate + fromAdded + fromSets {
            if seen.insert(id).inserted { result.append(id) }
        }
        return result
    }

    private struct ExerciseGroup {
        let exerciseId: String
        let exerciseName: String
        let sets: [SetEntry]
    }

    private func groupedSets(_ sets: [SetEntry]) -> [ExerciseGroup] {
        var seen: [String] = []
        var grouped: [String: [SetEntry]] = [:]
        for set in sets.sorted(by: { $0.orderIndex < $1.orderIndex }) {
            if !seen.contains(set.exerciseId) { seen.append(set.exerciseId) }
            grouped[set.exerciseId, default: []].append(set)
        }
        return seen.map { id in
            ExerciseGroup(
                exerciseId: id,
                exerciseName: workoutStore.exercise(byId: id)?.name ?? String(localized: "unknownExercise", bundle: .module),
                sets: grouped[id] ?? []
            )
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    private func formatRestTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - Flow Layout (for chips)

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = layout(in: proposal.width ?? 0, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(in: bounds.width, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                proposal: ProposedViewSize(subviews[index].sizeThatFits(.unspecified))
            )
        }
    }

    private func layout(in width: CGFloat, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxWidth = max(maxWidth, x)
        }
        return (CGSize(width: maxWidth, height: y + rowHeight), positions)
    }
}

extension WorkoutSessionScreen {
    /// "1: 8 × 60 kg" on a completed-set chip.
    func chipText(index: Int, set: SetEntry, unit: String) -> String {
        let head = "\(index + 1): \(set.reps)"
        guard let w = set.weight else { return head }
        return "\(head) × \(formatWeight(w)) \(weightUnitLabel(unit))"
    }

    /// "8 reps × 72.5 kg" (or just "8 reps") as one string.
    func setSummary(_ set: SetEntry) -> String {
        let reps = String(localized: "\(set.reps) reps", bundle: .module)
        guard let w = set.weight else { return reps }
        let unit = workoutStore.exercise(byId: set.exerciseId)?.unit ?? "kg"
        return "\(reps) × \(formatWeight(w)) \(weightUnitLabel(unit))"
    }
}
