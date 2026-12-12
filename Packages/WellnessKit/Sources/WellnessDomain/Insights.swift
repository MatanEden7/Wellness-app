import Foundation
import WellnessModels

public let maxInsights = 3

/// The least data each rule needs before it can say anything. Shared by the rules
/// and by `InsightReadiness`, which tells a new user how long until the first one.
public enum InsightRules {
    /// Complete days (`DailyNutrition.isComplete`) behind a protein average.
    public static let proteinMinDays = 2
    /// Complete days behind a calorie average.
    public static let calorieMinDays = 3
    /// Buckets with training volume behind a volume comparison.
    public static let volumeMinBuckets = 3
    /// Logged days before insights can be expected: the calorie average and the
    /// volume trend, the everyday rules, both need three.
    public static let firstInsightDays = max(proteinMinDays, calorieMinDays, volumeMinBuckets)
    /// Logged days under which an empty card still says "getting to know you":
    /// past the minimums the rules may simply have found nothing yet, so the card
    /// stays until two weeks of logging rather than vanishing.
    public static let learningDays = 14
}

public func generateInsights(_ view: AnalyticsView) -> [Insight] {
    rankInsights(allInsights(view))
}

/// The top insights, leaving out any the user dismissed within the cooldown, so the
/// next one moves up into its place (I-5).
public func generateInsights(_ view: AnalyticsView, hiding dismissals: InsightDismissals, now: Date) -> [Insight] {
    rankInsights(allInsights(view).filter { !dismissals.isHidden($0, now: now) })
}

/// Every insight the rules find, unranked.
func allInsights(_ view: AnalyticsView) -> [Insight] {
    var found: [Insight] = []
    found.append(contentsOf: plateauInsights(view))
    found.append(contentsOf: personalBestInsights(view))
    if let i = proteinShortfall(view) { found.append(i) }
    if let i = calorieDrift(view) { found.append(i) }
    if let i = volumeDrop(view) { found.append(i) }
    if let i = sleepDebt(view) { found.append(i) }
    if let i = consistencyWin(view) { found.append(i) }
    if let i = neglectedMuscle(view) { found.append(i) }
    return found
}

/// The top `limit` insights, best first, with a positive one (a personal best, a
/// streak) always leading when there is one: opening on a win keeps the card
/// encouraging (I-4). The rest follow by priority.
public func rankInsights(_ found: [Insight], limit: Int = maxInsights) -> [Insight] {
    let byPriority = found.sorted { $0.priority > $1.priority }
    guard limit > 0 else { return [] }
    guard let lead = byPriority.first(where: { $0.tone == .positive }) else {
        return Array(byPriority.prefix(limit))
    }
    var rest = byPriority
    if let i = rest.firstIndex(of: lead) { rest.remove(at: i) }
    return [lead] + Array(rest.prefix(limit - 1))
}

private func plateauInsights(_ view: AnalyticsView) -> [Insight] {
    view.plateaus.filter(\.isPlateau).prefix(2).map { p in
        Insight(
            kind: .plateau, tone: .warning, subjectId: p.exerciseId,
            values: [
                "weight": p.lastTopWeightKg,
                "days": Double(p.daysSinceIncrease),
                "sessions": Double(p.sessionsAtWeight),
            ],
            priority: 60 + p.daysSinceIncrease
        )
    }
}

private func personalBestInsights(_ view: AnalyticsView) -> [Insight] {
    view.plateaus.filter(\.isPersonalBest).prefix(1).map { p in
        Insight(
            kind: .personalBest, tone: .positive, subjectId: p.exerciseId,
            values: [
                "e1rm": view.strength[p.exerciseId]?.sessions.last?.e1rm ?? 0
            ],
            priority: 90
        )
    }
}

private func proteinShortfall(_ view: AnalyticsView) -> Insight? {
    guard let goal = view.targets.proteinGoal, goal > 0 else { return nil }
    guard let recent = view.completeProtein.tailAverage(7), view.completeProtein.observedCount >= InsightRules.proteinMinDays else { return nil }
    guard recent < goal * 0.85 else { return nil }
    return Insight(kind: .proteinShortfall, tone: .warning,
                   values: ["actual": recent, "goal": goal], priority: 70)
}

private func calorieDrift(_ view: AnalyticsView) -> Insight? {
    guard let goal = view.targets.calorieGoal, goal > 0 else { return nil }
    guard let recent = view.completeCalories.tailAverage(7), view.completeCalories.observedCount >= InsightRules.calorieMinDays else { return nil }
    let ratio = recent / goal
    guard ratio <= GoalScoring.lowCalorieShare || ratio >= 1.15 else { return nil }
    return Insight(kind: .calorieDrift, tone: .neutral,
                   values: ["actual": recent, "goal": goal, "direction": ratio >= 1 ? 1 : -1],
                   priority: 50)
}

private func volumeDrop(_ view: AnalyticsView) -> Insight? {
    var points = view.volume.points
    // The trailing bucket is partial while it is still in progress; comparing it to
    // full buckets would report a drop that isn't real.
    if let last = points.last, bucketEnd(last.t, view.bucket) > view.range.endExclusive {
        points.removeLast()
    }
    points = points.filter(\.hasValue)
    guard points.count >= InsightRules.volumeMinBuckets, let latest = points.last?.value else { return nil }
    let earlier = points.dropLast().compactMap(\.value)
    let baseline = earlier.reduce(0, +) / Double(earlier.count)
    guard baseline > 0, latest < baseline * 0.7 else { return nil }
    return Insight(kind: .volumeDrop, tone: .warning,
                   values: ["drop": 1 - (latest / baseline)], priority: 65)
}

private func bucketEnd(_ start: Date, _ bucket: AnalyticsBucket) -> Date {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current
    switch bucket {
    case .day:   return cal.date(byAdding: .day, value: 1, to: start) ?? start
    case .week:  return cal.date(byAdding: .day, value: 7, to: start) ?? start
    case .month: return cal.date(byAdding: .month, value: 1, to: start) ?? start
    }
}

private func sleepDebt(_ view: AnalyticsView) -> Insight? {
    // Only people who track sleep can be "short" on it.
    guard view.targets.tracksSleep else { return nil }
    let recent = Array(view.goalDays.suffix(7))
    guard recent.count >= 7 else { return nil }
    let short = recent.filter { !$0.met.contains(.sleep) }.count
    guard short >= 3 else { return nil }
    return Insight(kind: .sleepDebt, tone: .warning,
                   values: ["nights": Double(short), "goal": view.targets.sleepGoalHours],
                   priority: 55)
}

private func consistencyWin(_ view: AnalyticsView) -> Insight? {
    guard view.currentStreak >= 7 else { return nil }
    return Insight(kind: .consistencyWin, tone: .positive,
                   values: ["days": Double(view.currentStreak)], priority: 85)
}

/// Muscles every balanced program trains; a gap in a small one (forearms, calves)
/// isn't worth an insight.
private let majorMuscles: [MuscleGroup] = [.chest, .back, .shoulders, .quadriceps, .hamstrings, .glutes]

private func neglectedMuscle(_ view: AnalyticsView) -> Insight? {
    // The unlabelled bucket isn't a muscle.
    var labelled = view.setsPerMuscle.filter { $0.key != Aggregators.unlabelledMuscle }
    // A big muscle never trained is the most neglected of all, but it is absent
    // from the map (L6). Added at 0 (under its enum key, which the UI localizes)
    // when every stored name — Hebrew or English — is a known muscle.
    let groups = labelled.keys.map { MuscleGroup(legacy: $0) }
    if !groups.isEmpty, !groups.contains(nil) {
        for muscle in majorMuscles where !groups.contains(muscle) {
            labelled[muscle.rawValue] = 0
        }
    }
    let total = labelled.values.reduce(0, +)
    guard total >= 30, labelled.count >= 3 else { return nil }
    let sorted = labelled.sorted {
        $0.value != $1.value ? $0.value < $1.value : $0.key < $1.key
    }
    guard let lowest = sorted.first, lowest.value <= total / 20 else { return nil }
    return Insight(kind: .neglectedMuscle, tone: .neutral, subjectId: lowest.key,
                   values: ["sets": Double(lowest.value)], priority: 40)
}
