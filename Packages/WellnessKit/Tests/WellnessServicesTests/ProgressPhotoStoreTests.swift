import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import WellnessTestSupport
@testable import WellnessServices

@Suite("Progress photos — on-device storage")
struct ProgressPhotoStoreTests {
    private func makeStore() -> ProgressPhotoStore {
        ProgressPhotoStore(directory: URL.temporaryDirectory
            .appending(path: "photos-\(UUID().uuidString)", directoryHint: .isDirectory))
    }

    /// A 2000×1000 JPEG carrying a GPS location, as a phone camera writes it.
    private func cameraJPEG() throws -> Data {
        let ctx = try #require(CGContext(
            data: nil, width: 2000, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 2000, height: 1000))
        let image = try #require(ctx.makeImage())
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil))
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 32.08, kCGImagePropertyGPSLongitude: 34.78]
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }

    private func properties(_ data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
    }

    @Test("save, load, list and delete; files are kept out of the device backup")
    func roundTrip() throws {
        let store = makeStore()
        defer { store.deleteAll() }
        let data = Data([1, 2, 3])
        let id = try store.save(data)
        #expect(store.load(id) == data)
        #expect(store.exists(id))
        #expect(store.allIds() == [id])
        let url = try #require(store.url(for: id))
        #expect(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try store.directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        store.delete([id])
        #expect(store.load(id) == nil)
        #expect(store.allIds().isEmpty)
    }

    @Test("only generated ids map to files: a path cannot escape the folder")
    func idsAreChecked() throws {
        let store = makeStore()
        #expect(store.url(for: "../../secret") == nil)
        #expect(store.url(for: "") == nil)
        #expect(throws: (any Error).self) { try store.save(Data([1]), id: "../x") }
    }

    @Test("orphans go, referenced photos stay; delete-all removes the folder")
    func orphansAndDeleteAll() throws {
        let store = makeStore()
        let keep = try store.save(Data([1]))
        let drop = try store.save(Data([2]))
        #expect(store.removeOrphans(keeping: [keep]) == 1)
        #expect(store.allIds() == [keep])
        #expect(store.load(drop) == nil)
        store.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: store.directory.path(percentEncoded: false)))
    }

    @Test("a picked photo is re-encoded smaller and without its location")
    func reencodeStripsMetadata() throws {
        let original = try cameraJPEG()
        #expect(try properties(original)[kCGImagePropertyGPSDictionary] != nil, "the fixture carries GPS")
        let stored = try #require(ProgressPhotoStore.jpeg(from: original))
        let props = try properties(stored)
        #expect(props[kCGImagePropertyGPSDictionary] == nil)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == ProgressPhotoStore.maxPixelSize)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == ProgressPhotoStore.maxPixelSize / 2)
        #expect(ProgressPhotoStore.jpeg(from: Data("not an image".utf8)) == nil)
    }

    @Test("a saved photo decodes for display at most maxPixelSize on its longest side; a missing one is nil")
    func imageForDisplay() throws {
        let store = makeStore()
        defer { store.deleteAll() }
        let id = try store.save(try cameraJPEG())
        let image = try #require(store.image(id, maxPixelSize: 300))
        #expect(max(image.width, image.height) == 300)
        #expect(store.image("missing") == nil)
    }
}
