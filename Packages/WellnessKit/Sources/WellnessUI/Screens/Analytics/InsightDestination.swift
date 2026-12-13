import WellnessModels
import WellnessServices

/// Where tapping an insight takes the user: the one place they can act on it (I-2).
public enum InsightDestination: Equatable {
    /// A place a widget or intent could also open.
    case link(WellnessDeepLink)
    /// A screen pushed at the root of `tab`.
    case route(AppRoute, AppTab)

    public init(_ kind: InsightKind) {
        switch kind {
        case .proteinShortfall: self = .link(.newMeal)                       // add a protein-rich meal
        case .calorieDrift: self = .link(.meals)                             // today's meals
        case .sleepDebt: self = .link(.sleep)
        case .plateau, .neglectedMuscle: self = .route(.workoutTemplates, .workouts)
        case .volumeDrop: self = .link(.workouts)
        case .personalBest, .consistencyWin: self = .link(.analytics)
        // Deep insights (I-7)
        case .sleepPerformance: self = .link(.sleep)
        case .proteinStrength: self = .link(.meals)
        case .consistencyWeight, .bestTrainingTime, .bestTrainingDay: self = .link(.workouts)
        }
    }

    public var isAnalytics: Bool { self == .link(.analytics) }
}

extension AppRouter {
    /// Opens `destination` from its tab's root, so a second tap doesn't stack screens.
    public func open(_ destination: InsightDestination) {
        switch destination {
        case .link(let link):
            open(link)
        case .route(let route, let tab):
            popToRoot(tab: tab)
            navigate(to: route, in: tab)
        }
    }
}
