import Foundation

/// The fasting windows the timer offers (Pro, `ReleaseScope.proFasting`). "16:8"
/// means 16 hours without food and an 8-hour eating window; `custom` takes its
/// hours from the user, within `customHoursRange`.
public enum FastingPreset: String, CaseIterable, Codable, Sendable, Hashable {
    case sixteenEight = "16:8"
    case eighteenSix = "18:6"
    case twentyFour = "20:4"
    case custom

    /// Hours without food; nil for `custom`.
    public var fastingHours: Int? {
        switch self {
        case .sixteenEight: 16
        case .eighteenSix: 18
        case .twentyFour: 20
        case .custom: nil
        }
    }

    /// Custom fasts the timer accepts, hours. Capped at a day: longer fasts need a
    /// doctor's supervision, and the app gives no medical advice.
    public static let customHoursRange: ClosedRange<Int> = 12...24
    /// What the custom stepper starts at.
    public static let defaultCustomHours = 14

    /// The fast length in minutes for this preset (`customHours` for `custom`,
    /// clamped to `customHoursRange`).
    public func targetMinutes(customHours: Int = FastingPreset.defaultCustomHours) -> Int {
        let hours = fastingHours ?? min(max(customHours, Self.customHoursRange.lowerBound),
                                        Self.customHoursRange.upperBound)
        return hours * 60
    }
}

/// One fast: started, with a target length, and ended when the user stops it.
/// At most one is active (`endedAt == nil`) at a time; `FastingFeatureStore`
/// enforces that.
public struct FastingSession: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var startedAt: Date
    /// The planned fast, minutes.
    public var targetMinutes: Int
    public var preset: FastingPreset
    /// nil while the fast is running.
    public var endedAt: Date?
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString, startedAt: Date, targetMinutes: Int,
        preset: FastingPreset, endedAt: Date? = nil, updatedAt: Date
    ) {
        self.id = id
        self.startedAt = startedAt
        self.targetMinutes = max(targetMinutes, 1)
        self.preset = preset
        self.endedAt = endedAt
        self.updatedAt = updatedAt
    }

    public var isActive: Bool { endedAt == nil }

    /// When the planned fast is over.
    public var targetEnd: Date { startedAt.addingTimeInterval(TimeInterval(targetMinutes * 60)) }

    /// Time fasted so far (or in all, once ended). Never negative.
    public func elapsed(at now: Date) -> TimeInterval {
        max((endedAt ?? now).timeIntervalSince(startedAt), 0)
    }

    /// Time left to the target; zero once reached.
    public func remaining(at now: Date) -> TimeInterval {
        max(TimeInterval(targetMinutes * 60) - elapsed(at: now), 0)
    }

    /// 0…1 toward the target (capped at 1).
    public func progress(at now: Date) -> Double {
        min(elapsed(at: now) / TimeInterval(targetMinutes * 60), 1)
    }

    /// The fast lasted (or has lasted) its full target.
    public func reachedTarget(at now: Date) -> Bool { elapsed(at: now) >= TimeInterval(targetMinutes * 60) }
}
