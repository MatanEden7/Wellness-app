import Foundation
import WellnessModels

public struct CalendarScheduleGenerator: Sendable {
    public let profile: UserProfile
    public let language: AppLanguage

    public init(profile: UserProfile, language: AppLanguage = .english) {
        self.profile = profile
        self.language = language
    }

    private func text(_ english: String, _ hebrew: String) -> String {
        language == .hebrew ? hebrew : english
    }

    public struct MealTemplateRef: Sendable {
        public let id: String
        public let name: String
        public let origin: TemplateOrigin
        /// The slot the template was generated for (CAL-9); nil for user/legacy templates.
        public let slot: MealSlot?

        public init(id: String, name: String, origin: TemplateOrigin, slot: MealSlot? = nil) {
            self.id = id; self.name = name; self.origin = origin; self.slot = slot
        }
    }

    public struct WorkoutTemplateRef: Sendable {
        public let id: String
        public let name: String
        public let origin: TemplateOrigin
        /// `.physio` for rehab templates (CAL-10); nil for training/legacy templates.
        public let kind: WorkoutTemplateKind?

        public init(id: String, name: String, origin: TemplateOrigin, kind: WorkoutTemplateKind? = nil) {
            self.id = id; self.name = name; self.origin = origin; self.kind = kind
        }
    }

    /// - Parameter includeSleep: Pass `false` when rebuilding the schedule after
    ///   a content regeneration (Improvement #7/SET-5/SET-6 flows) — the sleep
    ///   reminder isn't tied to a template and already exists, so regenerating
    ///   it here would insert a duplicate every time the user's profile changes.
    public func buildSchedule(
        workoutTemplates: [WorkoutTemplateRef],
        mealTemplates: [MealTemplateRef],
        now: Date = .now,
        includeSleep: Bool = true,
        makeId: () -> String
    ) -> [ScheduledEvent] {
        var events: [ScheduledEvent] = []
        events.append(contentsOf: buildWorkoutEvents(workoutTemplates, now: now, makeId: makeId))
        events.append(contentsOf: buildMealEvents(mealTemplates, now: now, makeId: makeId))
        if includeSleep {
            events.append(buildSleepEvent(now: now, makeId: makeId))
        }
        return events
    }

    // MARK: - Workouts

    private static let workoutHour = 7

    private static let physioHour = 18

    /// Training templates fill the weekly rotation. Physio templates (CAL-10) are
    /// scheduled separately as short sessions on the non-training days, so rehab
    /// work never displaces a training slot. With no free day (7 training days)
    /// they follow the first training days in the evening.
    private func buildWorkoutEvents(
        _ templates: [WorkoutTemplateRef],
        now: Date,
        makeId: () -> String
    ) -> [ScheduledEvent] {
        let physio = templates.filter { $0.kind == .physio }
        let training = templates.filter { $0.kind != .physio }
        let generated = training.filter { $0.origin == .generated }
        let main = generated.isEmpty ? training : generated

        let cal = Calendar(identifier: .gregorian)
        let firstDay = cal.startOfDay(for: now)
        let scheduleDays = getScheduleDays()
        var events: [ScheduledEvent] = []

        func weekly(_ template: WorkoutTemplateRef, weekday: Int, hour: Int) -> ScheduledEvent {
            let firstOccurrence = Self.nextWeekdayOnOrAfter(firstDay, weekday, cal: cal)
            var components = cal.dateComponents([.year, .month, .day], from: firstOccurrence)
            components.hour = hour
            return ScheduledEvent(
                id: makeId(),
                title: template.name,
                type: .workout,
                scheduledAt: cal.date(from: components)!,
                recurrenceType: .weekly,
                recurrenceDays: [weekday],
                templateId: template.id
            )
        }

        if !main.isEmpty {
            for (i, weekday) in scheduleDays.enumerated() {
                events.append(weekly(main[i % main.count], weekday: weekday, hour: Self.workoutHour))
            }
        }

        if !physio.isEmpty {
            let restDays = Self.weekdayFillOrder.filter { !scheduleDays.contains($0) }
            let days = restDays.isEmpty ? Array(scheduleDays.prefix(2)) : Array(restDays.prefix(3))
            for (i, weekday) in days.enumerated() {
                events.append(weekly(physio[i % physio.count], weekday: weekday, hour: Self.physioHour))
            }
        }
        return events
    }

    // MARK: - Meals

    private func buildMealEvents(
        _ mealTemplates: [MealTemplateRef],
        now: Date,
        makeId: () -> String
    ) -> [ScheduledEvent] {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.startOfDay(for: now)
        let times = mealTimes()
        var events: [ScheduledEvent] = []

        let generated = mealTemplates.filter { $0.origin == .generated }
        let pool = generated.isEmpty ? mealTemplates : generated
        // Templates carrying a slot pair by slot identity (CAL-9), so a slot the
        // meal generator skipped keeps its own title instead of shifting every
        // later one. Legacy templates without slots fall back to position, with
        // no wraparound.
        let bySlot = Dictionary(
            pool.compactMap { t in t.slot.map { ($0, t) } },
            uniquingKeysWith: { first, _ in first }
        )
        let usesSlots = !bySlot.isEmpty

        for (i, entry) in times.enumerated() {
            let template: MealTemplateRef?
            if usesSlots {
                template = bySlot[entry.slot]
            } else {
                template = i < pool.count ? pool[i] : nil
            }
            var c = cal.dateComponents([.year, .month, .day], from: today)
            c.hour = entry.hour; c.minute = entry.minute

            events.append(ScheduledEvent(
                id: makeId(),
                title: template?.name ?? entry.slot.label(language),
                type: .meal,
                scheduledAt: cal.date(from: c)!,
                recurrenceType: .daily,
                templateId: template?.id
            ))
        }
        return events
    }

    // MARK: - Sleep

    private static let bedtimeHour = 22

    private func buildSleepEvent(now: Date, makeId: () -> String) -> ScheduledEvent {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.startOfDay(for: now)
        var c = cal.dateComponents([.year, .month, .day], from: today)
        c.hour = Self.bedtimeHour

        return ScheduledEvent(
            id: makeId(),
            title: text("Sleep", "שינה"),
            type: .sleep,
            scheduledAt: cal.date(from: c)!,
            recurrenceType: .daily
        )
    }

    // MARK: - Helpers

    private func mealTimes() -> [MealSlotPlan.Entry] {
        MealSlotPlan.entries(forMealCount: profile.mealCountPerDay)
    }

    static func nextWeekdayOnOrAfter(_ from: Date, _ weekday: Int, cal: Calendar = .init(identifier: .gregorian)) -> Date {
        let current = cal.component(.weekday, from: from)
        let delta = (weekday - current + 7) % 7
        return cal.date(byAdding: .day, value: delta, to: from)!
    }

    private static let weekdayFillOrder = [1, 2, 3, 4, 5, 6, 7]

    private func getScheduleDays() -> [Int] {
        Self.workoutWeekdays(trainingDays: profile.trainingDaysPerWeek)
    }

    /// The weekdays (1 = Sunday) workouts land on for `trainingDays` a week.
    /// Public so onboarding's summary can show the week before anything is built.
    public static func workoutWeekdays(trainingDays: Int) -> [Int] {
        let count = min(max(trainingDays, 1), 7)
        switch count {
        case 1: return [1] // Sunday
        case 2: return [1, 4] // Sun, Wed
        case 3: return [1, 3, 5] // Sun, Tue, Thu
        case 4: return [1, 2, 4, 5] // Sun, Mon, Wed, Thu
        default: return Array(Self.weekdayFillOrder.prefix(count))
        }
    }
}
