#if canImport(AppKit)
import Foundation
import SwiftUI
import Testing
import WellnessModels
import WellnessStores
import WellnessTestSupport
import WellnessTrainer
@testable import WellnessUI

/// The screens and sheets that are not `AppRoute`s: the shell, the start-path chooser, the
/// trainer screens and every sheet. Each is constructed the way its presenter does, with
/// real fixture data.
enum DirectScreen: String, CaseIterable, Sendable, CustomTestStringConvertible {
    // Shell and first run
    case appShell, startPath, joinWithCode
    case setupOverlayIdle, setupOverlayRunning, setupOverlayFailed
    // Trainer (sample roster at `referenceNow`)
    case trainerRoster, trainerRosterEmpty, trainerClientFirst, trainerClientLast
    case clientPlan, clientWorkout, clientMeal, clientChartsWeek, clientChartsMonth, invite
    // Meals
    case foodEditorNew, foodEditorEdit, foodSelector, micronutrientsDay, micronutrientsWeek
    // Workouts
    case setEdit, setEditBodyweight, exercisePicker, exerciseEditorNew, exerciseEditorEdit
    case workoutHistory, exerciseProgressList, strengthProgress
    // Calendar, sleep, weight
    case eventSchedulingNew, eventSchedulingEdit, addSleepNew, addSleepEdit, bodyWeightSheet

    var testDescription: String { rawValue }

    /// The idle setup overlay renders nothing by design.
    var drawsContent: Bool { self != .setupOverlayIdle }

    /// Screens that read no store need only one dataset.
    var datasets: [RenderDatasetKind] {
        switch self {
        case .startPath, .joinWithCode, .setupOverlayIdle, .setupOverlayRunning, .setupOverlayFailed,
             .trainerRoster, .trainerRosterEmpty, .trainerClientFirst, .trainerClientLast,
             .clientPlan, .clientWorkout, .clientMeal, .clientChartsWeek, .clientChartsMonth, .invite,
             .setEdit, .setEditBodyweight:
            [.empty]
        default:
            RenderDatasetKind.allCases
        }
    }

    @MainActor
    func view(_ h: StoreHarness) -> AnyView {
        switch self {
        case .appShell: return AnyView(AppShell())
        case .startPath: return AnyView(StartPathScreen(path: .constant(nil)))
        case .joinWithCode: return AnyView(JoinWithCodeScreen(selection: .constant(nil)))
        case .setupOverlayIdle: return AnyView(SetupOverlay(progress: Self.progress(.idle), retry: {}))
        case .setupOverlayRunning: return AnyView(SetupOverlay(progress: Self.progress(.running), retry: {}))
        case .setupOverlayFailed: return AnyView(SetupOverlay(progress: Self.progress(.failed), retry: {}))

        case .trainerRoster:
            return AnyView(TrainerRosterScreen(entries: Self.roster(), isSample: true, onBack: {}))
        case .trainerRosterEmpty:
            return AnyView(TrainerRosterScreen(entries: [], isSample: false))
        case .trainerClientFirst: return AnyView(Self.clientScreen(Self.roster().first))
        case .trainerClientLast: return AnyView(Self.clientScreen(Self.roster().last))
        case .clientPlan: return AnyView(ClientPlanScreen(dataset: Self.dataset()))
        case .clientWorkout:
            let data = Self.dataset()
            return AnyView(ClientWorkoutScreen(session: data.workouts[0], exerciseNames: data.exerciseNames))
        case .clientMeal:
            let data = Self.dataset()
            return AnyView(ClientMealScreen(meal: data.meals[0], dataset: data))
        case .clientChartsWeek: return AnyView(ClientChartsView(dataset: Self.dataset(), range: Self.week))
        case .clientChartsMonth: return AnyView(ClientChartsView(dataset: Self.dataset(), range: Self.month))
        case .invite: return AnyView(InviteScreen(store: InviteStore(defaults: TestDefaults.make())))

        case .foodEditorNew: return AnyView(FoodEditorSheet(food: nil))
        case .foodEditorEdit: return AnyView(FoodEditorSheet(food: Fixture.food(id: "edit", name: "Rice", brand: "Acme")))
        case .foodSelector: return AnyView(FoodSelectorSheet(onSelect: { _ in }))
        case .micronutrientsDay: return AnyView(MicronutrientsScreen(meals: h.meals.todayMeals, isWeek: false))
        case .micronutrientsWeek: return AnyView(MicronutrientsScreen(meals: h.meals.weekMeals, isWeek: true))

        case .setEdit:
            return AnyView(SetEditSheet(entry: Fixture.setEntry(reps: 8, weight: 60), unit: "kg", onSave: { _ in }, onDelete: { _ in }))
        case .setEditBodyweight:
            return AnyView(SetEditSheet(entry: Fixture.setEntry(reps: 12), unit: "bodyweight", onSave: { _ in }, onDelete: { _ in }))
        case .exercisePicker: return AnyView(ExercisePickerSheet(onAdd: { _ in }))
        case .exerciseEditorNew: return AnyView(ExerciseEditorSheet(exercise: nil))
        case .exerciseEditorEdit:
            return AnyView(ExerciseEditorSheet(exercise: Fixture.exercise(id: "edit", name: "Squat", primaryMuscle: "legs", equipment: [.barbellRack])))
        case .workoutHistory: return AnyView(WorkoutHistoryScreen())
        case .exerciseProgressList: return AnyView(ExerciseProgressListScreen())
        case .strengthProgress:
            return AnyView(StrengthProgressSection(
                allSessions: h.workouts.recentSessions,
                period: DateInterval(start: at(2026, 2, 8), end: referenceNow)))

        case .eventSchedulingNew: return AnyView(EventSchedulingSheet(event: nil, date: referenceNow))
        case .eventSchedulingEdit:
            return AnyView(EventSchedulingSheet(
                event: Fixture.event(id: "edit", title: "Workout", type: .workout, scheduledAt: at(2026, 3, 2, 18),
                                     recurrence: .weekly, recurrenceDays: [2, 4]),
                date: referenceNow, occurrenceDate: referenceNow))
        case .addSleepNew: return AnyView(AddSleepSheet())
        case .addSleepEdit:
            return AnyView(AddSleepSheet(entry: Fixture.sleep(id: "edit", startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 7), quality: 4)))
        case .bodyWeightSheet: return AnyView(BodyWeightSheet())
        }
    }

    // MARK: - Fixture data

    @MainActor private static func progress(_ phase: SetupProgress.Phase) -> SetupProgress {
        let p = SetupProgress()
        p.phase = phase
        return p
    }

    // Custom ranges ending at `referenceNow`: `.week` / `.month` are measured from the real
    // clock, which would leave the fixed sample data outside the window and draw nothing.
    private static let week = ActivityRange.custom(start: at(2026, 3, 4, 0), end: at(2026, 3, 10, 23))
    private static let month = ActivityRange.custom(start: at(2026, 1, 10, 0), end: at(2026, 3, 10, 23))

    // Generating the sample clients (eight weeks of history each) costs more than rendering
    // a screen, so it is done once.
    private static let sampleRoster: [RosterEntry] = SampleRoster.triaged(now: referenceNow)
    private static let sampleDatasets: [String: ClientDataset] = Dictionary(
        uniqueKeysWithValues: sampleRoster.map { ($0.traineeId, SampleRoster.dataset(for: $0.traineeId, now: referenceNow)) })

    private static func roster() -> [RosterEntry] { sampleRoster }

    private static func dataset() -> ClientDataset { sampleDatasets[sampleRoster[0].traineeId]! }

    @MainActor private static func clientScreen(_ entry: RosterEntry?) -> some View {
        // The sample roster always has clients; an empty one is a bug in the fixture.
        let entry = entry ?? roster()[0]
        return TrainerClientScreen(entry: entry, dataset: sampleDatasets[entry.traineeId]!)
    }
}

struct DirectCase: Sendable, CustomTestStringConvertible {
    let screen: DirectScreen
    let language: RenderLanguage
    let dataset: RenderDatasetKind
    var testDescription: String { "\(screen) · \(language.testDescription) · \(dataset.testDescription)" }

    static var all: [DirectCase] {
        DirectScreen.allCases.flatMap { screen in
            RenderLanguage.allCases.flatMap { language in
                screen.datasets.map { DirectCase(screen: screen, language: language, dataset: $0) }
            }
        }
    }
}
#endif
