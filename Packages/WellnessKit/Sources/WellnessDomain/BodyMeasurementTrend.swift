import Foundation
import WellnessModels

/// One site's series for the Analytics chart (Pro, F5): the measured points in
/// time order, the latest value and the change since the first one in range.
/// Entries that skipped the site are left out, never drawn as zero.
public struct BodyMeasurementTrend: Equatable, Sendable {
    public struct Point: Equatable, Sendable, Identifiable {
        public var date: Date
        public var cm: Double
        public var id: Date { date }
    }

    public var site: BodyMeasurementSite
    public var points: [Point]

    public var latest: Point? { points.last }

    /// Latest minus first, cm, rounded to 0.1; nil with fewer than two points.
    public var changeCm: Double? {
        guard points.count >= 2, let first = points.first, let last = points.last else { return nil }
        return ((last.cm - first.cm) * 10).rounded() / 10
    }

    public static func build(
        _ entries: [BodyMeasurementEntry], site: BodyMeasurementSite, since start: Date? = nil
    ) -> BodyMeasurementTrend {
        let points = entries
            .filter { e in start.map { e.recordedAt >= $0 } ?? true }
            .compactMap { e in e.value(site).map { Point(date: e.recordedAt, cm: $0) } }
            .sorted { $0.date < $1.date }
        return BodyMeasurementTrend(site: site, points: points)
    }

    /// The site to show first: the one with the most points (ties: the order of
    /// `BodyMeasurementSite.allCases`, waist first); waist when nothing is measured.
    public static func defaultSite(_ entries: [BodyMeasurementEntry]) -> BodyMeasurementSite {
        var best = BodyMeasurementSite.waist, bestCount = 0
        for site in BodyMeasurementSite.allCases {
            let n = entries.filter { $0.value(site) != nil }.count
            if n > bestCount { best = site; bestCount = n }
        }
        return best
    }
}
