import Foundation

/// Polls `condition` until it holds or `timeout` passes, and returns its final value,
/// so a test reads `#expect(await eventually { writer.saved.count == 1 })`.
///
/// For work that finishes "soon" on another task (a debounce, an observation
/// callback). The only place in the test suite where a short sleep is allowed:
/// everything else waits on a condition, never on a fixed duration. The timeout is
/// generous on purpose: it costs nothing when the condition holds, and a loaded CI
/// machine must not turn "soon" into a failure.
@MainActor
public func eventually(
    timeout: Duration = .seconds(5),
    _ condition: @MainActor @Sendable () -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
        if condition() { return true }
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(2)) // hygiene:allow(fixed-sleep) the polling interval itself
    }
    return condition()
}
