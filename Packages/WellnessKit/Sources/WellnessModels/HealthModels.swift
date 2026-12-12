import Foundation

/// Records read from Apple Health (iPhone + Apple Watch). Read-only in the app:
/// they are shown and counted, never edited or written back.
public enum HealthImport {
    /// Prefix on the id of a `SleepEntry` / `BodyWeightEntry` that came from Health,
    /// so the UI can tell it from one the user logged here.
    public static let idPrefix = "hk:"
}

extension SleepEntry {
    /// Read from Apple Health rather than logged in the app.
    public var isImported: Bool { id.hasPrefix(HealthImport.idPrefix) }
}

extension BodyWeightEntry {
    /// Read from Apple Health rather than logged in the app.
    public var isImported: Bool { id.hasPrefix(HealthImport.idPrefix) }
}

/// The kind of a Health workout, reduced to what the app shows.
public enum HealthActivity: String, Codable, Sendable, CaseIterable {
    case strength, running, walking, cycling, swimming, hiit, yoga, other
}

/// A workout recorded in Apple Health — usually by the Apple Watch's Workout app.
public struct HealthWorkout: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var activity: HealthActivity
    public var start: Date
    public var end: Date
    public var energyKcal: Double?
    public var distanceKm: Double?
    public var averageHeartRate: Double?
    /// The app or device that recorded it ("Workout", "Strava" …).
    public var sourceName: String
    /// Written by this app (a finished session synced out); never shown as an import.
    public var isFromThisApp: Bool

    public init(
        id: String, activity: HealthActivity, start: Date, end: Date,
        energyKcal: Double? = nil, distanceKm: Double? = nil, averageHeartRate: Double? = nil,
        sourceName: String, isFromThisApp: Bool = false
    ) {
        self.id = id; self.activity = activity; self.start = start; self.end = end
        self.energyKcal = energyKcal; self.distanceKm = distanceKm
        self.averageHeartRate = averageHeartRate
        self.sourceName = sourceName; self.isFromThisApp = isFromThisApp
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Today's activity from Health. Every field is optional: no Watch, no data, or
/// a permission the user turned off all read as "nothing".
public struct HealthDaySummary: Codable, Hashable, Sendable {
    public var steps: Int?
    public var activeEnergyKcal: Double?
    public var exerciseMinutes: Double?
    public var restingHeartRate: Double?
    public var latestHeartRate: Double?

    public init(
        steps: Int? = nil, activeEnergyKcal: Double? = nil, exerciseMinutes: Double? = nil,
        restingHeartRate: Double? = nil, latestHeartRate: Double? = nil
    ) {
        self.steps = steps; self.activeEnergyKcal = activeEnergyKcal
        self.exerciseMinutes = exerciseMinutes
        self.restingHeartRate = restingHeartRate; self.latestHeartRate = latestHeartRate
    }

    public static let empty = HealthDaySummary()

    public var isEmpty: Bool {
        steps == nil && activeEnergyKcal == nil && exerciseMinutes == nil
            && restingHeartRate == nil && latestHeartRate == nil
    }
}

/// One stretch of sleep as Health stores it (a single "asleep" sample).
public struct HealthSleepSample: Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var isFromThisApp: Bool

    public init(start: Date, end: Date, isFromThisApp: Bool = false) {
        self.start = start; self.end = end; self.isFromThisApp = isFromThisApp
    }
}

/// One weigh-in as Health stores it.
public struct HealthWeightSample: Hashable, Sendable {
    public var id: String
    public var date: Date
    public var kg: Double
    public var isFromThisApp: Bool

    public init(id: String, date: Date, kg: Double, isFromThisApp: Bool = false) {
        self.id = id; self.date = date; self.kg = kg; self.isFromThisApp = isFromThisApp
    }
}

/// What Apple Health knows about the person, for "Fill from Apple Health" in
/// onboarding (O-3). Every field is optional: Health may not have it, or the
/// user may have refused that type.
public struct HealthBodyProfile: Codable, Hashable, Sendable {
    /// "male" / "female" / "other", the profile's spelling.
    public var sex: String?
    public var dateOfBirth: DateComponents?
    public var heightCm: Double?
    public var weightKg: Double?

    public init(sex: String? = nil, dateOfBirth: DateComponents? = nil,
                heightCm: Double? = nil, weightKg: Double? = nil) {
        self.sex = sex; self.dateOfBirth = dateOfBirth
        self.heightCm = heightCm; self.weightKg = weightKg
    }

    public static let empty = HealthBodyProfile()

    public var isEmpty: Bool { sex == nil && dateOfBirth == nil && heightCm == nil && weightKg == nil }

    /// Whole years old on `date`, or nil without a full birth date.
    public func ageYears(on date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Int? {
        guard let dob = dateOfBirth, dob.year != nil, dob.month != nil, dob.day != nil else { return nil }
        var components = dob
        components.calendar = calendar
        guard let birth = calendar.date(from: components) else { return nil }
        return calendar.dateComponents([.year], from: birth, to: date).year
    }
}
