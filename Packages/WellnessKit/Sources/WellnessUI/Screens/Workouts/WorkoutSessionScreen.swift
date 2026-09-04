import SwiftUI
import WellnessModels
import WellnessStores

public struct WorkoutSessionScreen: View {
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss

    let sessionId: String

    @State private var session: WorkoutSession?
    @State private var template: WorkoutTemplate?
    @State private var templateExercises: [TemplateExercise] = []
    @State private var showExercisePicker = false
    @State private var showFinishConfirm = false
    @State private var elapsedSeconds: Int = 0
    @State private var timer: Timer?
    @State private var currentExerciseIndex = 0

    // Rest timer
    @State private var restTimerRemaining: Int? = nil
    @State private var restTimerTotal: Int = 0
    @State private var restTimer: Timer?
    @State private var restExerciseName: String = ""

    public init(sessionId: String) {
        self.sessionId = sessionId
    }

    public var body: some View {
        Group {
            if let session {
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
                    Button { showFinishConfirm = true } label: {
                        Image(systemName: "stop.fill")
                    }
                }
            }
        }
        .confirmationDialog(String(localized: "finishWorkoutQuestion", bundle: .module), isPresented: $showFinishConfirm) {
            Button(String(localized: "completeWorkout", bundle: .module)) {
                Task {
                    try? await workoutStore.endSession(sessionId)
                    dismiss()
                }
            }
            Button(String(localized: "cancel", bundle: .module), role: .cancel) {}
        }
        .sheet(isPresented: $showExercisePicker) {
            NavigationStack {
                ExercisePickerSheet(sessionId: sessionId)
            }
        }
        .task {
            await workoutStore.loadExercises()
            session = await workoutStore.session(byId: sessionId)
            if let tId = session?.templateId {
                template = workoutStore.templates.first { $0.id == tId }
                templateExercises = template?.exercises.sorted { $0.orderIndex < $1.orderIndex } ?? []
            }
            startTimer()
        }
        .onDisappear {
            timer?.invalidate()
            restTimer?.invalidate()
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
        let currentTemplateEx = currentExerciseId.flatMap { eId in
            templateExercises.first { $0.exerciseId == eId }
        }

        VStack(spacing: 0) {
            statsHeader(session, exerciseCount: exerciseIds.count)

            if !exerciseIds.isEmpty {
                progressSection(session, exerciseIds: exerciseIds, currentIndex: safeIndex)
            }

            if let exercise = currentExercise {
                exerciseContent(
                    session: session,
                    exercise: exercise,
                    templateExercise: currentTemplateEx,
                    exerciseIds: exerciseIds,
                    currentIndex: safeIndex
                )
            } else {
                emptyState
            }
        }
    }

    // MARK: - Stats Header

    @ViewBuilder
    private func statsHeader(_ session: WorkoutSession, exerciseCount: Int) -> some View {
        HStack(spacing: 0) {
            statColumn(
                icon: "timer",
                value: formatDuration(elapsedSeconds),
                label: String(localized: "duration", bundle: .module)
            )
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
        let totalTarget = templateExercises.reduce(0) { $0 + $1.defaultSets }
        let totalDone = session.sets.count
        let progress = totalTarget > 0 ? Double(totalDone) / Double(totalTarget) : 0

        VStack(spacing: 6) {
            ProgressView(value: min(progress, 1.0))
                .tint(Color.accentColor)

            Text(String(format: String(localized: "exerciseXOfY", bundle: .module), currentIndex + 1, exerciseIds.count))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    // MARK: - Exercise Content

    @ViewBuilder
    private func exerciseContent(
        session: WorkoutSession,
        exercise: Exercise,
        templateExercise: TemplateExercise?,
        exerciseIds: [String],
        currentIndex: Int
    ) -> some View {
        let completedSets = session.sets.filter { $0.exerciseId == exercise.id }
        let targetSets = templateExercise?.defaultSets ?? 3
        let isExerciseComplete = completedSets.count >= targetSets
        let isResting = restTimerRemaining != nil

        ScrollView {
            VStack(spacing: 0) {
                if !isResting {
                    exerciseHeader(
                        exercise: exercise,
                        exerciseIds: exerciseIds,
                        currentIndex: currentIndex
                    )
                }

                if isResting {
                    restTimerView()
                } else if isExerciseComplete {
                    exerciseCompleteCard(completedCount: targetSets)
                } else {
                    currentSetDisplay(
                        exercise: exercise,
                        templateExercise: templateExercise,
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
            session: session,
            exercise: exercise,
            templateExercise: templateExercise,
            completedSets: completedSets,
            targetSets: targetSets,
            isExerciseComplete: isExerciseComplete,
            isResting: isResting,
            exerciseIds: exerciseIds,
            currentIndex: currentIndex
        )
    }

    // MARK: Exercise Header Card

    @ViewBuilder
    private func exerciseHeader(exercise: Exercise, exerciseIds: [String], currentIndex: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.name)
                    .font(.title3.bold())
                if let muscle = exercise.primaryMuscle {
                    Text(muscleLabel(muscle))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            HStack(spacing: 4) {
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
            }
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

    // MARK: Current Set Display (big reps + weight)

    @ViewBuilder
    private func currentSetDisplay(
        exercise: Exercise,
        templateExercise: TemplateExercise?,
        completedCount: Int,
        targetSets: Int
    ) -> some View {
        let reps = templateExercise?.defaultReps ?? 10
        let weight = templateExercise?.defaultWeight

        VStack(spacing: 8) {
            Text(String(format: String(localized: "setXOfY", bundle: .module), completedCount + 1, targetSets))
                .font(.caption.weight(.semibold))
                .tracking(1.5)
                .foregroundStyle(.secondary)

            Text("\(reps)")
                .font(.system(size: 80, weight: .bold, design: .rounded))
                .foregroundStyle(Color.accentColor)

            Text(String(localized: "reps", bundle: .module).uppercased())
                .font(.subheadline.weight(.medium))
                .tracking(2)
                .foregroundStyle(.secondary)

            if let w = weight, w > 0 {
                Text("\(String(format: "%.1f", w)) \(weightUnitLabel(exercise.unit))")
                    .font(.title3.bold())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
            }
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }

    // MARK: Exercise Complete

    @ViewBuilder
    private func exerciseCompleteCard(completedCount: Int) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
            Text(String(localized: "exerciseComplete", bundle: .module))
                .font(.title3.bold())
            Text(String(format: String(localized: "setsCompletedCount", bundle: .module), completedCount))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Rest Timer View

    @ViewBuilder
    private func restTimerView() -> some View {
        if let remaining = restTimerRemaining {
            let progress = restTimerTotal > 0 ? 1.0 - (Double(remaining) / Double(restTimerTotal)) : 0
            let isLow = remaining <= 10

            VStack(spacing: 16) {
                HStack(spacing: 6) {
                    Text(String(localized: "restTimerUppercase", bundle: .module))
                        .font(.caption.weight(.semibold))
                        .tracking(1.5)
                        .foregroundStyle(Color.accentColor.opacity(0.7))
                }

                Text(formatRestTime(remaining))
                    .font(.system(size: 64, weight: .bold, design: .monospaced))
                    .foregroundStyle(isLow ? .red : Color.accentColor)
                    .contentTransition(.numericText())

                ProgressView(value: min(progress, 1.0))
                    .tint(isLow ? .red : Color.accentColor)
                    .padding(.horizontal, 40)

                HStack(spacing: 24) {
                    Button {
                        if remaining > 15 {
                            restTimerRemaining = remaining - 15
                        }
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.title2)
                            .foregroundStyle(remaining > 15 ? .orange : .secondary)
                    }
                    .disabled(remaining <= 15)

                    Text("-15")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("+15")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)

                    Button {
                        restTimerRemaining = remaining + 15
                        restTimerTotal = max(restTimerTotal, remaining + 15)
                    } label: {
                        Image(systemName: "plus.circle")
                            .font(.title2)
                            .foregroundStyle(.green)
                    }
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

    // MARK: Completed Sets Chips

    @ViewBuilder
    private func completedSetsChips(sets: [SetEntry], exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "completedSets", bundle: .module))
                .font(.subheadline.weight(.semibold))

            FlowLayout(spacing: 8) {
                ForEach(Array(sets.enumerated()), id: \.element.id) { idx, set in
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(.green)
                        Text("\(idx + 1): \(set.reps)")
                            .font(.caption.weight(.semibold))
                        if let w = set.weight {
                            Text("× \(String(format: "%.0f", w))\(weightUnitLabel(exercise.unit))")
                                .font(.caption.bold())
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.green.opacity(0.1), in: Capsule())
                    .overlay(Capsule().stroke(.green.opacity(0.3), lineWidth: 1))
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
        session: WorkoutSession,
        exercise: Exercise,
        templateExercise: TemplateExercise?,
        completedSets: [SetEntry],
        targetSets: Int,
        isExerciseComplete: Bool,
        isResting: Bool,
        exerciseIds: [String],
        currentIndex: Int
    ) -> some View {
        let isLast = currentIndex >= exerciseIds.count - 1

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
                        showFinishConfirm = true
                    }
                } else {
                    actionButtonBody(
                        label: String(localized: "nextExercise", bundle: .module),
                        icon: "arrow.right",
                        color: .green
                    ) {
                        withAnimation { currentExerciseIndex = currentIndex + 1 }
                    }
                }
            } else {
                actionButtonBody(
                    label: String(format: String(localized: "completeSetNumber", bundle: .module), completedSets.count + 1),
                    icon: "checkmark.circle.fill",
                    color: Color.accentColor
                ) {
                    Task {
                        await completeSet(
                            exercise: exercise,
                            templateExercise: templateExercise,
                            existingSets: completedSets,
                            targetSets: targetSets
                        )
                    }
                }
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
                    Text(String(format: String(localized: "setsCompletedCount", bundle: .module), session.sets.count))
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 24)

                let groups = groupedSets(session.sets)
                ForEach(groups, id: \.exerciseId) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.exerciseName)
                            .font(.headline)
                        ForEach(Array(group.sets.enumerated()), id: \.element.id) { idx, set in
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                                Text(String(format: String(localized: "setNumber", bundle: .module), idx + 1) + ":")
                                    .font(.subheadline.weight(.medium))
                                Text(String(format: String(localized: "repsCount", bundle: .module), set.reps))
                                    .font(.subheadline)
                                if let w = set.weight {
                                    let unit = workoutStore.exercise(byId: set.exerciseId)?.unit ?? "kg"
                                    Text("× \(String(format: "%.1f", w)) \(weightUnitLabel(unit))")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                    .padding(16)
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
        restTimer?.invalidate()
        restTimerTotal = seconds
        restTimerRemaining = seconds
        restExerciseName = exerciseName
        restTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in
                guard let remaining = restTimerRemaining, remaining > 0 else {
                    stopRestTimer()
                    return
                }
                withAnimation(.linear(duration: 0.3)) {
                    restTimerRemaining = remaining - 1
                }
                if remaining - 1 <= 0 {
                    stopRestTimer()
                }
            }
        }
    }

    private func stopRestTimer() {
        restTimer?.invalidate()
        restTimer = nil
        restTimerRemaining = nil
    }

    // MARK: - Helpers

    private func completeSet(
        exercise: Exercise,
        templateExercise: TemplateExercise?,
        existingSets: [SetEntry],
        targetSets: Int
    ) async {
        let last = existingSets.last
        let restSec = last?.restSeconds ?? templateExercise?.defaultRestSeconds ?? 90
        let entry = SetEntry(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseId: exercise.id,
            orderIndex: session?.sets.count ?? 0,
            reps: last?.reps ?? templateExercise?.defaultReps ?? 10,
            weight: last?.weight ?? templateExercise?.defaultWeight,
            restSeconds: restSec
        )
        try? await workoutStore.addSet(entry)
        session = await workoutStore.session(byId: sessionId)

        let newCount = existingSets.count + 1
        if newCount < targetSets, restSec > 0 {
            startRestTimer(seconds: restSec, exerciseName: exercise.name)
        }
    }

    private func orderedExerciseIds(_ session: WorkoutSession) -> [String] {
        if !templateExercises.isEmpty {
            let fromTemplate = templateExercises
                .filter { !$0.isRest }
                .map(\.exerciseId)
            let fromSets = session.sets
                .map(\.exerciseId)
                .filter { id in !fromTemplate.contains(id) }
            var seen = Set<String>()
            var result: [String] = []
            for id in fromTemplate + fromSets {
                if seen.insert(id).inserted { result.append(id) }
            }
            return result
        }
        var seen: [String] = []
        for set in session.sets.sorted(by: { $0.orderIndex < $1.orderIndex }) {
            if !seen.contains(set.exerciseId) { seen.append(set.exerciseId) }
        }
        return seen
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

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if let session, session.endedAt == nil {
                elapsedSeconds = Int(Date.now.timeIntervalSince(session.startedAt))
            }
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
