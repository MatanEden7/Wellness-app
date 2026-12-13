import Foundation
import Observation
import os
import WellnessModels
import WellnessPersistence
import WellnessServices

/// Body measurements and progress photos (Pro, `ReleaseScope.proMeasurements`, F5).
/// Entries live in the database; photos are files in `ProgressPhotoStore`, on this
/// device only. Saving an entry deletes the photos it no longer lists; deleting an
/// entry deletes its photos.
@MainActor @Observable
public final class MeasurementFeatureStore {
    /// Oldest first.
    public private(set) var entries: [BodyMeasurementEntry] = []
    /// True after a failed load/save; the screen shows an alert and resets it.
    public var didFail = false

    private let store: any BodyMeasurementStore
    public let photos: ProgressPhotoStore
    private let now: @Sendable () -> Date
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "measurements")

    public init(
        store: any BodyMeasurementStore, photos: ProgressPhotoStore = ProgressPhotoStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.store = store
        self.photos = photos
        self.now = now
    }

    public var latest: BodyMeasurementEntry? { entries.last }

    public func load() async {
        do {
            entries = try await store.allBodyMeasurements()
        } catch {
            Self.log.error("load measurements failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    /// Saves (inserts or replaces) an entry. Refused when it holds nothing.
    @discardableResult
    public func save(_ entry: BodyMeasurementEntry) async -> Bool {
        guard entry.hasContent else { return false }
        var e = entry
        e.updatedAt = now()
        do {
            let previous = try await store.bodyMeasurement(byId: e.id)
            try await store.saveBodyMeasurement(e)
            if let previous {
                photos.delete(previous.photoIds.filter { !e.photoIds.contains($0) })
            }
            await load()
            return true
        } catch {
            Self.log.error("save measurement failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
    }

    @discardableResult
    public func delete(id: String) async -> Bool {
        do {
            let entry = try await store.bodyMeasurement(byId: id)
            try await store.deleteBodyMeasurement(id: id)
            photos.delete(entry?.photoIds ?? [])
            await load()
            return true
        } catch {
            Self.log.error("delete measurement failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return false
        }
    }

    /// Stores a picked photo (already a JPEG) and returns its id, or nil on failure.
    public func addPhoto(_ jpeg: Data) -> String? {
        do {
            return try photos.save(jpeg)
        } catch {
            Self.log.error("save photo failed: \(String(describing: error), privacy: .public)")
            didFail = true
            return nil
        }
    }

    /// Photos added in an editor that was then cancelled.
    public func discardPhotos(_ ids: [String]) { photos.delete(ids) }

    public func photoData(_ id: String) -> Data? { photos.load(id) }

    /// Removes photo files no saved entry refers to. Run after loading.
    @discardableResult
    public func removeOrphanPhotos() -> Int {
        photos.removeOrphans(keeping: Set(entries.flatMap(\.photoIds)))
    }
}
