import Foundation
import SwiftData
import WellnessModels
import WellnessPersistence

/// Platform-independent body-weight logging, so the rule (20-400 kg) is
/// unit-testable on macOS; `LogBodyWeightIntent` is a thin iOS wrapper (GAP-1).
public enum BodyWeightLogging {
    public static let validRangeKg: ClosedRange<Double> = 20...400

    public enum LoggingError: Error, Equatable, Sendable { case outOfRange }

    public static func record(weightKg: Double, store: any BodyWeightStore, now: Date = .now) async throws {
        guard weightKg.isFinite, validRangeKg.contains(weightKg) else { throw LoggingError.outOfRange }
        try await store.insertBodyWeightEntry(
            BodyWeightEntry(id: UUID().uuidString, recordedAt: now, kg: weightKg))
    }
}

#if os(iOS)
import AppIntents

/// Where App Intents get their store. The app may point this at its own
/// container (glue in App/WellnessApp.swift); otherwise the default opens the
/// user's store once.
public enum WellnessIntentEnvironment {
    nonisolated(unsafe) public static var makeBodyWeightStore: @Sendable () throws -> any BodyWeightStore = {
        SwiftDataStore(modelContainer: try WellnessContainer.create())
    }
}

public enum BodyWeightIntentError: Error, CustomLocalizedStringResourceConvertible {
    case outOfRange

    public var localizedStringResource: LocalizedStringResource {
        "Enter a weight between 20 and 400 kg"
    }
}

public struct LogMealIntent: AppIntent {
    nonisolated(unsafe) public static var title: LocalizedStringResource = "Log a Meal"
    nonisolated(unsafe) public static var description: IntentDescription = "Log a meal from your templates"
    nonisolated(unsafe) public static var openAppWhenRun = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        PendingDeepLinkStore().set(.newMeal)
        return .result()
    }
}

public struct StartWorkoutIntent: AppIntent {
    nonisolated(unsafe) public static var title: LocalizedStringResource = "Start Workout"
    nonisolated(unsafe) public static var description: IntentDescription = "Start a workout session"
    nonisolated(unsafe) public static var openAppWhenRun = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        PendingDeepLinkStore().set(.workouts)
        return .result()
    }
}

public struct StartSleepTimerIntent: AppIntent {
    nonisolated(unsafe) public static var title: LocalizedStringResource = "Start Sleep Timer"
    nonisolated(unsafe) public static var description: IntentDescription = "Begin tracking your sleep"
    nonisolated(unsafe) public static var openAppWhenRun = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        PendingDeepLinkStore().set(.sleep)
        return .result()
    }
}

public struct LogBodyWeightIntent: AppIntent {
    nonisolated(unsafe) public static var title: LocalizedStringResource = "Log Body Weight"
    nonisolated(unsafe) public static var description: IntentDescription = "Record your current body weight"

    @Parameter(title: "Weight (kg)")
    public var weightKg: Double

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        do {
            try await BodyWeightLogging.record(
                weightKg: weightKg, store: WellnessIntentEnvironment.makeBodyWeightStore())
        } catch BodyWeightLogging.LoggingError.outOfRange {
            throw BodyWeightIntentError.outOfRange
        }
        return .result(dialog: "Logged \(weightKg.formatted()) kg")
    }
}

public struct WellnessShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogMealIntent(),
            phrases: [
                "Log a meal in \(.applicationName)",
                "תעד ארוחה ב\(.applicationName)"
            ],
            shortTitle: "Log Meal",
            systemImageName: "fork.knife"
        )
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Start a workout in \(.applicationName)",
                "התחל אימון ב\(.applicationName)"
            ],
            shortTitle: "Start Workout",
            systemImageName: "dumbbell"
        )
        AppShortcut(
            intent: StartSleepTimerIntent(),
            phrases: [
                "Start sleep timer in \(.applicationName)",
                "התחל מעקב שינה ב\(.applicationName)"
            ],
            shortTitle: "Start Sleep",
            systemImageName: "moon.zzz"
        )
    }
}
#endif // os(iOS)
