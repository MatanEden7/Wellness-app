import Foundation
import WellnessModels
import WellnessServices

/// Brings the widgets and the Watch up to date after a write the stores didn't see
/// (`OutsideWrite`), and after a background refresh. Each ends in one
/// `WidgetSnapshotWriter.refresh()`: the snapshot is saved (the app's save also pushes the
/// Watch glance) and only the widget kinds whose data changed reload.
@MainActor
public final class OutsideWriteRefresh {
    private let inbox: WidgetActionInbox
    private let writer: WidgetSnapshotWriter
    private let bodyWeight: BodyWeightFeatureStore?
    private let health: HealthFeatureStore?

    public init(inbox: WidgetActionInbox, writer: WidgetSnapshotWriter,
                bodyWeight: BodyWeightFeatureStore? = nil, health: HealthFeatureStore? = nil) {
        self.inbox = inbox; self.writer = writer; self.bodyWeight = bodyWeight; self.health = health
    }

    /// After an outside write: write the queued taps, or reload what an intent saved.
    public func refresh(after write: OutsideWrite) async {
        switch write {
        case .taps: await inbox.drain()
        case .bodyWeight: await bodyWeight?.load()
        }
        await writer.refresh()
    }

    /// The periodic background refresh and each return to the foreground: Apple Health's
    /// numbers (steps, energy, heart rate), weigh-ins saved elsewhere, waiting taps.
    public func refreshAll() async {
        await health?.refresh()
        await bodyWeight?.load()
        await inbox.drain()
        await writer.refresh()
    }
}
