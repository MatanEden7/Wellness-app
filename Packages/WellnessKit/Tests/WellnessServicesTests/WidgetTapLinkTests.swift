import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

/// Where a tap on each placed Home Screen widget goes (§25): an empty widget opens its
/// one next action (`HomeWidgetReading.emptyLink`), a full one its screen. Built from
/// real snapshots through `content(snapshot:)`, as the extension does.
@Suite("Home Screen widgets — tap targets, empty and full")
struct WidgetTapLinkTests {
    static let now = at(2026, 9, 30, 12)
    static let kinds = HomeScreenWidgetKind.allCases

    enum State: String, CaseIterable, Sendable { case full, firstDay, blank }

    static func snapshot(_ state: State) -> WidgetSnapshot {
        switch state {
        case .blank:
            return WidgetSnapshot(updatedAt: now)
        case .firstDay:
            return WidgetSnapshot(
                kcalGoal: 2100, proteinGoal: 130, updatedAt: now, waterGlasses: 0, waterGoal: 8,
                sleepGoalHours: 8, fasting: WidgetFasting(nextTargetMinutes: 960), healthConnected: true)
        case .full:
            return WidgetSnapshot(
                todayKcal: 1240, kcalGoal: 2100, todayProtein: 80, proteinGoal: 130, todayCarbs: 140, todayFat: 40,
                workoutStreak: 4, lastWorkoutDate: now - 86_400,
                nextEvents: [WidgetEvent(id: "e|2026-09-30", title: "Legs", type: "workout", scheduledAt: now + 3600)],
                weekAdherence: (1...7).map { WidgetDayStatus(dayOfWeek: $0, mealsLogged: true, workoutDone: $0 % 2 == 0) },
                updatedAt: now, waterGlasses: 3, waterGoal: 8, steps: 6400,
                lastNightMinutes: 430, lastNightEndedAt: now - 5 * 3600, sleepGoalHours: 8,
                weightKg: 74.2, weightRecordedAt: now - 3600,
                weightTrend: [WidgetWeightPoint(date: now - 7 * 86_400, kg: 75), WidgetWeightPoint(date: now, kg: 74.2)],
                nextWorkouts: [WidgetEvent(id: "w|2026-09-30", title: "Legs", type: "workout", scheduledAt: now + 3600)],
                todayWorkoutsDone: 1, todayWorkoutsPlanned: 2,
                fasting: WidgetFasting(active: .init(startedAt: now - 10 * 3600, targetMinutes: 960), nextTargetMinutes: 960),
                healthConnected: true, activeEnergyKcal: 420, heartRate: 62, todayEventsDone: 1, todayEventsTotal: 3,
                insight: "Protein is up this week")
        }
    }

    static func content(_ kind: HomeScreenWidgetKind, _ state: State) -> HomeScreenWidgetContent {
        kind.content(snapshot: snapshot(state), family: .medium, at: now, unlocked: nil,
                     subscriptionEnabled: false, flagOn: { _ in false })
    }

    static func empty(_ content: HomeScreenWidgetContent) -> HomeWidgetEmpty? {
        switch content {
        case .reading(let r): r.empty
        case .nutrition(let n): n.empty
        default: nil
        }
    }

    @Test("every kind × state: an empty widget opens its action, a full one its screen; links parse back",
          arguments: kinds, State.allCases)
    func routes(_ kind: HomeScreenWidgetKind, _ state: State) {
        let content = Self.content(kind, state)
        let link = kind.tapLink(content)
        if let empty = Self.empty(content) {
            let card: HomeCardKind = kind == .nutrition ? .calories : kind.homeCard
            #expect(link == (HomeWidgetReading.emptyLink(card, empty) ?? kind.deepLink), "\(kind) \(empty)")
        } else {
            #expect(link == kind.deepLink, "\(kind) \(state) shows data: its screen")
        }
        #expect(WellnessDeepLink(url: link.url) == link, "\(link) must route")
    }

    @Test("full widgets are not empty, so they keep their screen", arguments: kinds)
    func fullIsFull(_ kind: HomeScreenWidgetKind) {
        let content = Self.content(kind, .full)
        #expect(Self.empty(content) == nil || kind == .quickLog, "\(kind) is empty on a full day")
    }

    /// A brand-new user: each empty widget's one next action.
    @Test("first day: tap opens the next action")
    func firstDay() {
        let expected: [HomeScreenWidgetKind: WellnessDeepLink] = [
            .calories: .newMeal, .protein: .newMeal, .carbs: .newMeal, .fat: .newMeal, .nutrition: .newMeal,
            .todayWorkouts: .workouts, .streak: .workouts,
            .sleep: .sleep, .lastNight: .sleep,
            .weight: .weighIn, .weightTrend: .weighIn,
            .nextWorkout: .calendar, .todaySchedule: .calendar,
        ]
        var got: [HomeScreenWidgetKind: WellnessDeepLink] = [:]
        for kind in Self.kinds { got[kind] = kind.tapLink(Self.content(kind, .firstDay)) }
        for (kind, link) in expected { #expect(got[kind] == link, "\(kind): \(String(describing: got[kind]))") }
        // No single action (the widget's own button, or Health): its screen.
        for kind in Self.kinds where expected[kind] == nil {
            #expect(got[kind] == kind.deepLink, "\(kind)")
        }
    }

    @Test("hidden, locked and no-snapshot widgets open the kind's screen")
    func nonReadings() {
        for kind in Self.kinds {
            #expect(kind.tapLink(.hidden) == kind.deepLink)
            #expect(kind.tapLink(.noSnapshot) == kind.deepLink)
            #expect(kind.tapLink(.locked(.fasting)) == kind.deepLink)
        }
    }

    @Test("the extension routes through tapLink, not the fixed deepLink")
    func extensionUsesTapLink() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Widgets/HomeScreenWidgets.swift"), encoding: .utf8)
        #expect(source.components(separatedBy: ".widgetURL(kind.tapLink(entry.content).url)").count - 1 == 2)
        #expect(!source.contains(".widgetURL(kind.deepLink.url)"))
    }
}
