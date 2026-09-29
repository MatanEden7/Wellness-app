import Foundation

public enum Equipment: String, Codable, Sendable, CaseIterable {
    case bodyweight, dumbbells, barbellRack, machines
    case bands, kettlebells, cable, pullupBar

    public var profileId: String {
        switch self {
        case .bodyweight:   "none"
        case .dumbbells:    "dumbbells"
        case .barbellRack:  "barbell_rack"
        case .machines:     "machines"
        case .bands:        "bands"
        case .kettlebells:  "kettlebells"
        case .cable:        "cable"
        case .pullupBar:    "pullup_bar"
        }
    }

    public static func forProfileId(_ id: String) -> Equipment? {
        allCases.first { $0.profileId == id }
    }
}

public enum BodyPart: String, Codable, Sendable, CaseIterable {
    case shoulder, back, knee, ankle, elbow, hip, neck

    public var profileId: String { rawValue }

    public static func forProfileId(_ id: String) -> BodyPart? {
        BodyPart(rawValue: id)
    }

    public func label(_ language: AppLanguage) -> String {
        language == .hebrew ? labelHe : labelEn
    }

    public var labelEn: String {
        switch self {
        case .shoulder: "Shoulder"
        case .back:     "Back"
        case .knee:     "Knee"
        case .ankle:    "Ankle"
        case .elbow:    "Elbow"
        case .hip:      "Hip"
        case .neck:     "Neck"
        }
    }

    public var labelHe: String {
        switch self {
        case .shoulder: "כתף"
        case .back:     "גב"
        case .knee:     "ברך"
        case .ankle:    "קרסול"
        case .elbow:    "מרפק"
        case .hip:      "ירך"
        case .neck:     "צוואר"
        }
    }
}

public enum MovementPattern: String, Codable, Sendable, CaseIterable {
    case squat, hinge, lunge
    case horizontalPush, verticalPush
    case horizontalPull, verticalPull
    case carry, coreBrace, isolation
}

public enum Mechanic: String, Codable, Sendable, CaseIterable {
    case compound, isolation
}

public enum LoadClass: String, Codable, Sendable, CaseIterable {
    case squatPattern, deadliftPattern, benchPattern, pressPattern
    case accessory, none
}

// MARK: - Language-independent vocabularies (ARC-6 / ALN-6)
//
// Stored model fields stay `String` (persistence is unchanged). These enums are how
// domain and UI code interpret those strings: `init(legacy:)` accepts every spelling
// that has ever been written — current keys, older keys, English catalog names and
// the Hebrew catalog names — so a lookup never depends on the language a row was
// seeded in.

public enum MuscleGroup: String, Codable, Sendable, CaseIterable {
    case chest, back, shoulders, biceps, triceps, forearms, traps
    case quadriceps, hamstrings, glutes, calves
    case core, cardio, rehab

    /// Key used by the localized muscle labels (`muscle<Key>` in the String Catalog).
    public var labelKey: String {
        "muscle" + rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }

    public init?(legacy raw: String) {
        let key = raw.trimmingCharacters(in: .whitespaces).lowercased()
        switch key {
        case "chest", "חזה":                          self = .chest
        case "back", "גב":                            self = .back
        case "shoulders", "shoulder", "כתפיים":       self = .shoulders
        case "biceps", "דו-ראשי":                     self = .biceps
        case "triceps", "תלת-ראשי":                   self = .triceps
        case "forearms", "אמות":                      self = .forearms
        case "traps", "טרפז":                         self = .traps
        case "quadriceps", "quads", "ארבע-ראשי":      self = .quadriceps
        case "hamstrings", "ירך אחורית":              self = .hamstrings
        case "glutes", "ישבן":                        self = .glutes
        case "calves", "שוקיים", "תאומים":            self = .calves
        case "core", "abs", "ליבה", "בטן":            self = .core
        case "cardio", "אירובי":                      self = .cardio
        case "rehab", "שיקום":                        self = .rehab
        default: return nil
        }
    }
}

public enum ExerciseUnit: String, Codable, Sendable, CaseIterable {
    case kg, bodyweight, band, minutes

    /// Metric mode: loaded work is counted in reps × weight; the others have no load.
    public var isLoaded: Bool { self == .kg }

    /// `lbs` is folded into kg-based storage: the catalog doesn't ship imperial
    /// exercises (GAP-12), so a legacy `lbs` row is treated as a loaded exercise.
    public init?(legacy raw: String) {
        switch raw.trimmingCharacters(in: .whitespaces).lowercased() {
        case "kg", "lbs", "lb":         self = .kg
        case "bodyweight", "bw":        self = .bodyweight
        case "band", "bands":           self = .band
        case "min", "minutes", "mins":  self = .minutes
        default: return nil
        }
    }
}

public enum ActivityLevel: String, Codable, Sendable, CaseIterable {
    case sedentary, light, moderate, active, veryActive, extraActive

    public var rawKey: String {
        switch self {
        case .veryActive:  "very_active"
        case .extraActive: "extra_active"
        default:           rawValue
        }
    }

    public var multiplier: Double {
        switch self {
        case .sedentary:   1.2
        case .light:       1.375
        case .moderate:    1.55
        case .active:      1.725
        case .veryActive:  1.9
        case .extraActive: 2.2
        }
    }

    public init?(legacy raw: String) {
        switch raw {
        case "sedentary":                        self = .sedentary
        case "light", "lightly_active":          self = .light
        case "moderate", "moderately_active":    self = .moderate
        case "active":                           self = .active
        case "very_active":                      self = .veryActive
        case "extra_active":                     self = .extraActive
        default: return nil
        }
    }
}
