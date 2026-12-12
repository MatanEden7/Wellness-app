import Foundation

/// Warm-up sets before the first working set of a loaded big lift — the two
/// ramp sets the session-length estimate already counts
/// (`WorkoutProgramming.warmupSetsPerCompound`): about 50% and 75% of the
/// working weight, on the 2.5 kg grid.
public enum WarmUp {
    public static let fractions: [Double] = [0.5, 0.75]
    public static let stepKg = 2.5

    /// Ascending, without repeats or anything under one step or at the working
    /// weight; empty when the working weight is too light to need a ramp.
    public static func weights(forWorkingWeight working: Double) -> [Double] {
        guard working > stepKg * 2 else { return [] }
        var result: [Double] = []
        for fraction in fractions {
            let w = (working * fraction / stepKg).rounded() * stepKg
            if w >= stepKg, w < working, !result.contains(w) { result.append(w) }
        }
        return result
    }
}
