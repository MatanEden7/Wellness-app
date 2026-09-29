import Foundation

/// The authoritative capability list — §3.5 of `docs/TRAINER_PLATFORM_PLAN.md`.
///
/// RLS policies, the invite terms screen, and the preset table all depend on
/// these exact strings. This enum is the single source of truth: the SQL check
/// constraint and preset definitions are generated from it, and a capability
/// that exists in SQL but not here is an invisible grant.
public enum Capability: String, CaseIterable, Sendable, Hashable, Codable {
    case readMeals          = "read:meals"
    case writeMeals         = "write:meals"
    case readWorkouts       = "read:workouts"
    case writeWorkouts      = "write:workouts"
    case readSleep          = "read:sleep"
    case readCalendar       = "read:calendar"
    case writeCalendar      = "write:calendar"
    case readBodyweight     = "read:bodyweight"
    case readTemplates      = "read:templates"
    case writeTemplates     = "write:templates"
    case readTargets        = "read:targets"
    case writeTargets       = "write:targets"
    case readProfile        = "read:profile"
    case writeProfile       = "write:profile"
    case writeSchedulePrefs = "write:schedule_prefs"

    /// There is deliberately no `write:sleep` and no `write:bodyweight`: a coach
    /// does not log another person's sleep or body weight. There is no
    /// `read:chat` either — chat access comes from being a party to the thread,
    /// never from a capability.
    public var isWrite: Bool { rawValue.hasPrefix("write:") }
}

/// The three presets offered at invite time. D5.
///
/// A trainee accepts a preset whole (D6 — no per-capability negotiation), and
/// the resulting capability set is *frozen onto the link* at accept time so a
/// later change to these definitions cannot silently widen an existing grant.
public enum LinkPreset: String, CaseIterable, Sendable, Codable {
    case viewer
    case coach
    case manager

    public var capabilities: Set<Capability> {
        switch self {
        case .viewer:
            return [
                .readMeals, .readWorkouts, .readSleep, .readCalendar,
                .readBodyweight,
                // read:templates is NOT optional for a viewer — see the
                // invariant below. Workout screens cannot render without it.
                .readTemplates,
            ]
        case .coach:
            return LinkPreset.viewer.capabilities.union([
                .readTargets,
                .writeWorkouts, .writeMeals, .writeCalendar, .writeTemplates,
            ])
        case .manager:
            return LinkPreset.coach.capabilities.union([
                .writeTargets, .readProfile, .writeProfile, .writeSchedulePrefs,
            ])
        }
    }
}

/// The capability set actually in force for a link.
///
/// Constructed from a preset at accept time and then stored verbatim. Reading a
/// preset's current definition instead of this would let a change to
/// `LinkPreset` retroactively alter what a trainee agreed to.
public struct GrantedCapabilities: Sendable, Hashable, Codable {
    public let preset: LinkPreset
    public let capabilities: Set<Capability>
    /// Visibility floor (D16). Rows whose own occurrence date is earlier than
    /// this are invisible to the holder, regardless of capability.
    public let visibleFrom: Date?

    /// Freezes a preset's capabilities. Call once, at accept time.
    public init(freezing preset: LinkPreset, visibleFrom: Date? = nil) {
        self.preset = preset
        self.capabilities = preset.capabilities
        self.visibleFrom = visibleFrom
    }

    /// Rehydrates a previously frozen grant — e.g. from the server. The stored
    /// set wins over the preset's current definition, deliberately.
    ///
    /// Validated against `CapabilityInvariant` (§3.5): a set that reads
    /// workouts without templates, or writes what it cannot read, breaks a
    /// screen rather than degrading it. Such a set is repaired by dropping the
    /// offending grants — never widened, and never a crash for bad wire input.
    public init(preset: LinkPreset, capabilities: Set<Capability>, visibleFrom: Date? = nil) {
        self.preset = preset
        self.capabilities = CapabilityInvariant.repaired(capabilities)
        self.visibleFrom = visibleFrom
    }

    public func allows(_ capability: Capability) -> Bool {
        capabilities.contains(capability)
    }

    /// Full check: capability *and* visibility floor. `occurredOn` is the row's
    /// own date, never its `updatedAt` — a meal dated 2024 but edited last week
    /// must stay behind a 2026 floor.
    public func allows(_ capability: Capability, occurredOn: Date) -> Bool {
        guard capabilities.contains(capability) else { return false }
        guard let floor = visibleFrom else { return true }
        return occurredOn >= floor
    }
}

// MARK: - Invariants

public enum CapabilityInvariant {
    /// Reading workouts requires reading templates.
    ///
    /// Not cosmetic: `WorkoutStore.load()` calls `allWorkoutTemplates()`
    /// unconditionally and `WorkoutSession.templateId` is non-optional, so a
    /// grant with workouts but not templates produces an empty workouts screen
    /// and sessions pointing at unreadable templates. The screen does not
    /// degrade — it breaks.
    public static func workoutsImplyTemplates(_ caps: Set<Capability>) -> Bool {
        caps.contains(.readWorkouts) ? caps.contains(.readTemplates) : true
    }

    /// Writing anything requires being able to read it.
    public static func writesImplyReads(_ caps: Set<Capability>) -> Bool {
        let pairs: [(Capability, Capability)] = [
            (.writeMeals, .readMeals),
            (.writeWorkouts, .readWorkouts),
            (.writeCalendar, .readCalendar),
            (.writeTemplates, .readTemplates),
            (.writeTargets, .readTargets),
            (.writeProfile, .readProfile),
        ]
        return pairs.allSatisfy { write, read in
            caps.contains(write) ? caps.contains(read) : true
        }
    }

    /// The largest subset of `caps` that satisfies the invariant.
    public static func repaired(_ caps: Set<Capability>) -> Set<Capability> {
        var result = caps
        if result.contains(.readWorkouts), !result.contains(.readTemplates) {
            result.remove(.readWorkouts)
        }
        // Removing a read can strand a write, so settle to a fixed point.
        var changed = true
        while changed {
            changed = false
            for (write, read) in writeReadPairs where result.contains(write) && !result.contains(read) {
                result.remove(write); changed = true
            }
        }
        return result
    }

    private static let writeReadPairs: [(Capability, Capability)] = [
        (.writeMeals, .readMeals), (.writeWorkouts, .readWorkouts),
        (.writeCalendar, .readCalendar), (.writeTemplates, .readTemplates),
        (.writeTargets, .readTargets), (.writeProfile, .readProfile),
    ]

    public static func holds(for caps: Set<Capability>) -> Bool {
        workoutsImplyTemplates(caps) && writesImplyReads(caps)
    }
}
