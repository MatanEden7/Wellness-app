import Foundation
@testable import WellnessUI

/// The UI string catalog. Older toolchains copy the raw `.xcstrings` into the
/// bundle; Xcode 27's SwiftPM compiles it to `.strings`, so fall back to the
/// source file, which is the file these audits are about anyway.
enum CatalogSource {
    static var url: URL? {
        if let bundled = Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings") {
            return bundled
        }
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Audit
            .deletingLastPathComponent()   // WellnessUITests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // WellnessKit
            .appending(path: "Sources/WellnessUI/Resources/Localizable.xcstrings")
        return FileManager.default.fileExists(atPath: source.path) ? source : nil
    }
}
