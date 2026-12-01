import Testing
import Foundation
import WellnessModels

// Shared plumbing for the golden replays: where the corpus lives, how it is read,
// compared, and written back.

// MARK: - Loading

/// Read from the source tree (the target excludes `Corpus/`, so it is not bundled).
let corpusDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Corpus", isDirectory: true)

/// Every corpus file a replay test reads. `everyCorpusFileIsReplayed` fails when the
/// directory holds a file that is not listed here (an orphan: delete it) or the list
/// names a file that is gone.
let replayedCorpusFiles: Set<String> = [
    "setup_engine.json", "workout_generation.json", "meal_generation.json",
    "nutrition_math.json", "portion_solver.json", "serving_kind_parsing.json",
    "rest_prescription.json", "schedule_generation.json", "export_roundtrip.json",
    "content_language_switch.json",
]

func goldenURL(_ name: String) -> URL {
    corpusDirectory.appendingPathComponent("\(name).json")
}

func loadGolden(_ name: String) throws -> [[String: Any]] {
    let data = try Data(contentsOf: goldenURL(name))
    return try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
}

func decodeProfile(_ object: [String: Any]) throws -> UserProfile {
    let data = try JSONSerialization.data(withJSONObject: object)
    return try JSONDecoder().decode(UserProfile.self, from: data)
}

func profileObject(_ p: UserProfile) throws -> [String: Any] {
    let data = try JSONEncoder().encode(p)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

func sameJSON(_ a: Any, _ b: Any) -> Bool {
    // Golden numbers were written rounded to 6 decimals; allow for that.
    if let x = a as? NSNumber, let y = b as? NSNumber, CFGetTypeID(x) != CFBooleanGetTypeID() {
        return abs(x.doubleValue - y.doubleValue) < 1e-5
    }
    if let x = a as? [Any], let y = b as? [Any] {
        return x.count == y.count && zip(x, y).allSatisfy { sameJSON($0, $1) }
    }
    if let x = a as? [String: Any], let y = b as? [String: Any] {
        return x.keys == y.keys && x.allSatisfy { sameJSON($0.value, y[$0.key]!) }
    }
    return (a as AnyObject).isEqual(b)
}

/// JSON round trip so numbers/strings compare exactly as they would from disk.
func normalized(_ value: Any) throws -> Any {
    let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
    return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
}

/// The corpus's on-disk format: sorted keys, two-space indent, `": "`, `[]` for empty,
/// whole numbers without a decimal point, a trailing newline. Foundation's pretty
/// printer writes `" : "`, blank lines in empty arrays and 17-digit doubles, which would
/// make every regeneration a whole-file diff.
func canonicalJSON(_ value: Any, indent: Int = 0) -> String {
    let pad = String(repeating: "  ", count: indent + 1)
    let end = String(repeating: "  ", count: indent)
    switch value {
    case let dict as [String: Any]:
        if dict.isEmpty { return "{}" }
        let body = dict.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.map {
            "\(pad)\(jsonString($0)): \(canonicalJSON(dict[$0]!, indent: indent + 1))"
        }
        return "{\n" + body.joined(separator: ",\n") + "\n\(end)}"
    case let array as [Any]:
        if array.isEmpty { return "[]" }
        let body = array.map { "\(pad)\(canonicalJSON($0, indent: indent + 1))" }
        return "[\n" + body.joined(separator: ",\n") + "\n\(end)]"
    case let string as String:
        return jsonString(string)
    case is NSNull:
        return "null"
    case let number as NSNumber:
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
        // Doubles use the shortest round-trip form; whole numbers parse back as integers.
        return CFNumberIsFloatType(number) ? "\(number.doubleValue)" : "\(number.int64Value)"
    default:
        preconditionFailure("not JSON: \(value)")
    }
}

func jsonString(_ s: String) -> String {
    var out = "\""
    for scalar in s.unicodeScalars {
        switch scalar {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        case "\u{08}": out += "\\b"
        case "\u{0C}": out += "\\f"
        case _ where scalar.value < 0x20: out += String(format: "\\u%04x", scalar.value)
        default: out.unicodeScalars.append(scalar)
        }
    }
    return out + "\""
}


// MARK: - Replay

/// Every field of `golden` that `actual` does not reproduce, as "label: key golden=… actual=…".
func fieldDivergences(golden: [String: Any], actual: [String: Any], label: String) -> [String] {
    golden.sorted(by: { $0.key < $1.key })
        .filter { !sameJSON($0.value, actual[$0.key] as Any) }
        .map { "\(label): \($0.key) golden=\($0.value) actual=\(actual[$0.key] ?? "nil")" }
}

/// Recomputes every golden entry from its own input fields and describes each field
/// that differs. Empty means every entry replays.
func divergences(
    _ golden: [[String: Any]], label: ([String: Any]) -> String,
    recompute: ([String: Any]) throws -> [String: Any]
) throws -> [String] {
    try golden.flatMap {
        fieldDivergences(
            golden: $0, actual: try normalized(recompute($0)) as! [String: Any], label: label($0))
    }
}

/// The profiles of workout_generation.json by `profileKey`: the corpus's shared cast.
func goldenProfiles() throws -> [String: UserProfile] {
    try Dictionary(uniqueKeysWithValues: loadGolden("workout_generation").map {
        ($0["profileKey"] as! String, try decodeProfile($0["profile"] as! [String: Any]))
    })
}
