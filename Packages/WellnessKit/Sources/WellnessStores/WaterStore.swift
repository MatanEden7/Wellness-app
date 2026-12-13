import Foundation
import Observation
import os
import WellnessModels
import WellnessPersistence
import WellnessServices

/// Water tracking (W3): today's glasses against a goal, one tap +1 / −1. Glass
/// size and goal live in `Preferences`; each day is one `WaterDay` record. When
/// Apple Health is connected (and the user left "write water" on), every glass is
/// also written as dietary water, and a −1 takes the newest one back.
@MainActor @Observable
public final class WaterFeatureStore {
    /// Today's record; nil until the first glass.
    public private(set) var today: WaterDay?
    /// The last seven days, oldest first, today included (days without water left out).
    public private(set) var week: [WaterDay] = []
    /// True after a failed load/save; the screen shows an alert and resets it.
    public var didFail = false
    /// After every change, so the widget snapshot can refresh.
    public var onChange: (@MainActor () -> Void)?

    private let store: any WaterStore
    private let prefs: Preferences
    private let health: HealthFeatureStore?
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "water")

    public init(
        store: any WaterStore, prefs: Preferences = Preferences(),
        health: HealthFeatureStore? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .wellnessGregorian
    ) {
        self.store = store
        self.prefs = prefs
        self.health = health
        self.now = now
        self.calendar = calendar
    }

    public var glasses: Int { today?.glasses ?? 0 }
    public var goal: Int { prefs.waterGoalGlasses }
    public var glassMl: Int { prefs.waterGlassMl }
    /// 0…1 toward the goal (capped at 1).
    public var progress: Double { goal > 0 ? min(Double(glasses) / Double(goal), 1) : 0 }
    public var reachedGoal: Bool { glasses >= goal }
    public var canAdd: Bool { glasses < WaterDay.maxGlasses }
    public var canRemove: Bool { glasses > 0 }

    private var todayDate: LocalDate { LocalDate(now(), calendar: calendar) }

    public func load() async {
        let day = todayDate
        do {
            today = try await store.waterDay(on: day)
            week = try await store.waterDays(from: day.adding(days: -6, calendar: calendar), through: day)
        } catch {
            Self.log.error("load water failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    /// +1 glass at the current glass size.
    @discardableResult
    public func addGlass() async -> Bool {
        await load()
        guard canAdd else { return false }
        let ml = prefs.waterGlassMl
        let at = now()
        let ok = await save(glasses: glasses + 1, glassMl: ml)
        if ok, prefs.waterWritesToHealth { await health?.record(waterMl: ml, at: at) }
        return ok
    }

    /// −1 glass; nothing below zero.
    @discardableResult
    public func removeGlass() async -> Bool {
        await load()
        guard canRemove else { return false }
        let ok = await save(glasses: glasses - 1, glassMl: today?.glassMl ?? prefs.waterGlassMl)
        if ok, prefs.waterWritesToHealth { await health?.removeLatestWater(on: todayDate) }
        return ok
    }

    private func save(glasses: Int, glassMl: Int) async -> Bool {
        let day = WaterDay(date: todayDate, glasses: glasses, glassMl: glassMl, updatedAt: now())
        do {
            try await store.saveWaterDay(day)
            await load()
            onChange?()
            return true
        } catch {
            Self.log.error("save water failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
    }
}
