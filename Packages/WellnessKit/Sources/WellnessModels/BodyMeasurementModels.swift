import Foundation

/// Where a body measurement is taken (Pro, `ReleaseScope.proMeasurements`).
/// Always centimetres.
public enum BodyMeasurementSite: String, CaseIterable, Codable, Sendable, Hashable {
    case waist, chest, hips, arm, thigh
}

/// One measuring session: any of the five sites in cm, an optional note, and the
/// ids of progress photos kept on this device only (`ProgressPhotoStore`). The
/// photos themselves never enter the database, the backup file or iCloud.
public struct BodyMeasurementEntry: Identifiable, Codable, Hashable, Sendable {
    /// Values the editor accepts, cm. Wide on purpose: an arm and a waist share it.
    public static let validCm: ClosedRange<Double> = 10...300
    /// The most photos one entry keeps.
    public static let maxPhotos = 4

    public var id: String
    public var recordedAt: Date
    public var waistCm: Double?
    public var chestCm: Double?
    public var hipsCm: Double?
    public var armCm: Double?
    public var thighCm: Double?
    public var note: String?
    /// File ids in `ProgressPhotoStore`; a photo taken on another device is not here.
    public var photoIds: [String]
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString, recordedAt: Date,
        waistCm: Double? = nil, chestCm: Double? = nil, hipsCm: Double? = nil,
        armCm: Double? = nil, thighCm: Double? = nil,
        note: String? = nil, photoIds: [String] = [], updatedAt: Date
    ) {
        self.id = id
        self.recordedAt = recordedAt
        self.waistCm = Self.clean(waistCm)
        self.chestCm = Self.clean(chestCm)
        self.hipsCm = Self.clean(hipsCm)
        self.armCm = Self.clean(armCm)
        self.thighCm = Self.clean(thighCm)
        self.note = note.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        self.photoIds = Array(photoIds.prefix(Self.maxPhotos))
        self.updatedAt = updatedAt
    }

    /// Out-of-range or non-finite values are dropped, and kept ones rounded to 0.1 cm.
    static func clean(_ cm: Double?) -> Double? {
        guard let cm, cm.isFinite, validCm.contains(cm) else { return nil }
        return (cm * 10).rounded() / 10
    }

    public func value(_ site: BodyMeasurementSite) -> Double? {
        switch site {
        case .waist: waistCm
        case .chest: chestCm
        case .hips: hipsCm
        case .arm: armCm
        case .thigh: thighCm
        }
    }

    public mutating func set(_ site: BodyMeasurementSite, _ cm: Double?) {
        let v = Self.clean(cm)
        switch site {
        case .waist: waistCm = v
        case .chest: chestCm = v
        case .hips: hipsCm = v
        case .arm: armCm = v
        case .thigh: thighCm = v
        }
    }

    /// At least one site measured, or a photo: an entry worth saving.
    public var hasContent: Bool {
        BodyMeasurementSite.allCases.contains { value($0) != nil } || !photoIds.isEmpty
    }
}
