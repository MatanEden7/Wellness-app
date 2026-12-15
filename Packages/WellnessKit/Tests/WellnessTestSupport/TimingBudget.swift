import Foundation

/// The one way a test asserts "fast enough" (docs/TESTING.md, "Timing tests").
///
/// A single wall-clock reading is noise on a loaded machine: one slow sample fails the
/// run. So a timing test measures the work several times and keeps the **median**,
/// and compares it with a budget scaled by `TimingBudget.scale`:
///
/// - 1 in the fast suite: the budget is the real regression signal.
/// - `coverageScale` under coverage instrumentation, which slows every line it counts.
///   `tools/test.sh coverage` sets `WELLNESS_COVERAGE=1`; `LLVM_PROFILE_FILE` (set by
///   `swift test --enable-code-coverage` itself) is detected too.
/// - `WELLNESS_TIMING_SCALE=<n>` overrides both, for a slow machine.
public enum TimingBudget {
    /// How much slower an instrumented build may be. Measured: the food-search
    /// keystrokes run about 3× slower with coverage on; 5 leaves room for load.
    public static let coverageScale = 5.0

    public static var isCoverageRun: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["WELLNESS_COVERAGE"] == "1" || env["LLVM_PROFILE_FILE"] != nil
    }

    public static var scale: Double {
        let env = ProcessInfo.processInfo.environment
        if let raw = env["WELLNESS_TIMING_SCALE"], let value = Double(raw), value > 0 { return value }
        return isCoverageRun ? coverageScale : 1
    }

    /// `budget` for this run: the fast-suite number times `scale`.
    public static func budget(_ budget: Duration) -> Duration { budget * scale }

    /// The median of `runs` timings of `work`. Odd `runs` keeps it a real sample.
    public static func median(runs: Int = 5, _ work: () throws -> Void) rethrows -> Duration {
        let clock = ContinuousClock()
        var samples: [Duration] = []
        for _ in 0..<max(runs, 1) { samples.append(try clock.measure(work)) }
        return samples.sorted()[samples.count / 2]
    }

    /// `work` timed against `baseline`: each round times the two back to back, so both
    /// see the same load. `ratio` is the median of the rounds' ratios (the load-immune
    /// regression signal); `work` is the median of `work`'s own timings.
    public static func versus(
        runs: Int = 3, _ work: () throws -> Void, baseline: () throws -> Void
    ) rethrows -> (ratio: Double, work: Duration) {
        let clock = ContinuousClock()
        var ratios: [Double] = []
        var works: [Duration] = []
        for _ in 0..<max(runs, 1) {
            let w = try clock.measure(work)
            let b = try clock.measure(baseline)
            works.append(w)
            ratios.append(w / b)
        }
        return (ratios.sorted()[ratios.count / 2], works.sorted()[works.count / 2])
    }

    /// As `median(runs:_:)`, for async work.
    @MainActor
    public static func median(runs: Int = 5, _ work: @MainActor () async throws -> Void) async rethrows -> Duration {
        let clock = ContinuousClock()
        var samples: [Duration] = []
        for _ in 0..<max(runs, 1) {
            let start = clock.now
            try await work()
            samples.append(clock.now - start)
        }
        return samples.sorted()[samples.count / 2]
    }
}
