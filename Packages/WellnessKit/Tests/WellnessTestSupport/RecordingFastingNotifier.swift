import Foundation
import WellnessModels
import WellnessStores

/// Records what `FastingFeatureStore` asked to post or withdraw, in order.
public final class RecordingFastingNotifier: FastingEndNotifying, @unchecked Sendable {
    public enum Call: Equatable, Sendable {
        case schedule(FastingSession)
        case cancel
    }

    private let lock = NSLock()
    private var recorded: [Call] = []

    public init() {}

    public var calls: [Call] { lock.withLock { recorded } }

    public func schedule(_ session: FastingSession) async { lock.withLock { recorded.append(.schedule(session)) } }
    public func cancel() async { lock.withLock { recorded.append(.cancel) } }
}
