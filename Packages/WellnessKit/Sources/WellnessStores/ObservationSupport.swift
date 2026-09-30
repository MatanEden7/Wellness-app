import Foundation
import Observation

/// Re-arming wrapper around `withObservationTracking`: calls `handler` after every
/// change to anything `track` reads, for as long as the app lives. The handler
/// runs on a later main-actor turn, after the mutation has finished, so it can
/// read the new values.
@MainActor
func observeForever(track: @escaping @MainActor () -> Void, handler: @escaping @MainActor () -> Void) {
    withObservationTracking {
        track()
    } onChange: {
        Task { @MainActor in
            handler()
            observeForever(track: track, handler: handler)
        }
    }
}
