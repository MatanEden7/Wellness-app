import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Progress photos for body measurements (Pro, `ReleaseScope.proMeasurements`).
///
/// Privacy decisions (docs/FEATURE_BRIEFS.md, F5 measurements):
/// - **On the device only.** Each photo is a JPEG file in Application Support /
///   `ProgressPhotos`. Nothing here talks to a network, and no photo is analysed.
/// - **Not in iCloud.** The database row holds only the photo's id, so iCloud sync
///   (when it is switched on) never carries the image; the folder is also marked
///   `isExcludedFromBackup`, so the device's iCloud / computer backup skips it.
/// - **Not in the backup file.** `BackupService` exports measurements without photo
///   ids; a restore on the same device keeps the photos an entry already had.
/// - **Locked at rest.** Files are written with complete file protection (iOS).
/// - **Deleted with the data.** "Delete all my data" and deleting an entry or a
///   photo remove the files.
public struct ProgressPhotoStore: Sendable {
    public let directory: URL

    public init(directory: URL = ProgressPhotoStore.defaultDirectory) {
        self.directory = directory
    }

    /// Application Support / ProgressPhotos.
    public static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "ProgressPhotos", directoryHint: .isDirectory)
    }

    /// The file behind `id`. Ids are generated here (UUIDs); anything else is refused.
    public func url(for id: String) -> URL? {
        guard UUID(uuidString: id) != nil else { return nil }
        return directory.appending(path: "\(id).jpg")
    }

    /// Writes `jpeg` as a new photo and returns its id.
    @discardableResult
    public func save(_ jpeg: Data, id: String = UUID().uuidString) throws -> String {
        try prepareDirectory()
        guard let url = url(for: id) else { throw CocoaError(.fileWriteInvalidFileName) }
        #if os(iOS)
        try jpeg.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try jpeg.write(to: url, options: [.atomic])
        #endif
        var file = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? file.setResourceValues(values)
        return id
    }

    public func load(_ id: String) -> Data? {
        url(for: id).flatMap { try? Data(contentsOf: $0) }
    }

    public func exists(_ id: String) -> Bool {
        url(for: id).map { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) } ?? false
    }

    public func delete(_ ids: [String]) {
        for id in ids {
            if let url = url(for: id) { try? FileManager.default.removeItem(at: url) }
        }
    }

    /// Every photo id on disk.
    public func allIds() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
        return names.compactMap { name in
            guard name.hasSuffix(".jpg") else { return nil }
            let id = String(name.dropLast(4))
            return UUID(uuidString: id) != nil ? id : nil
        }.sorted()
    }

    /// Removes photos no entry refers to (an entry deleted on another device, an
    /// editor closed without saving). Returns how many went.
    @discardableResult
    public func removeOrphans(keeping referenced: Set<String>) -> Int {
        let orphans = allIds().filter { !referenced.contains($0) }
        delete(orphans)
        return orphans.count
    }

    /// "Delete all my data": the whole folder goes.
    public func deleteAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The longest side a stored photo keeps, pixels: enough for a full-screen view.
    public static let maxPixelSize = 1600

    /// Re-encodes picked image data (HEIC, PNG, JPEG…) as a JPEG of at most
    /// `maxPixelSize`, upright. Only the pixels are written, so camera metadata —
    /// GPS location included — never reaches the stored file. nil when `data`
    /// isn't an image.
    public static func jpeg(from data: Data, maxPixelSize: Int = ProgressPhotoStore.maxPixelSize,
                            quality: Double = 0.8) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    /// A decoded image for display, at most `maxPixelSize` on its longest side.
    public func image(_ id: String, maxPixelSize: Int = ProgressPhotoStore.maxPixelSize) -> CGImage? {
        guard let data = load(id), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var dir = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
    }
}
