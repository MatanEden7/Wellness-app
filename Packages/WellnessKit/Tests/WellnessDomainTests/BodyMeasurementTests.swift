import Foundation
import Testing
import WellnessDomain
import WellnessModels
import WellnessTestSupport

@Suite("Body measurements — entry rules and trend")
struct BodyMeasurementTests {
    private func entry(_ date: Date, waist: Double? = nil, arm: Double? = nil) -> BodyMeasurementEntry {
        BodyMeasurementEntry(recordedAt: date, waistCm: waist, armCm: arm, updatedAt: date)
    }

    @Test("values outside 10–300 cm or not finite are dropped; kept ones round to 0.1")
    func cleaning() {
        let d = at(2026, 3, 1)
        let e = BodyMeasurementEntry(recordedAt: d, waistCm: 80.04, chestCm: 9.9, hipsCm: 300.1,
                                     armCm: .nan, thighCm: 55.55, updatedAt: d)
        #expect(e.waistCm == 80)
        #expect(e.chestCm == nil && e.hipsCm == nil && e.armCm == nil)
        #expect(e.thighCm == 55.6)
        var f = e
        f.set(.chest, 101.26)
        #expect(f.value(.chest) == 101.3)
        f.set(.chest, -1)
        #expect(f.value(.chest) == nil)
    }

    @Test("an entry needs a value or a photo; photos are capped; a blank note is nil")
    func content() {
        let d = at(2026, 3, 1)
        #expect(!BodyMeasurementEntry(recordedAt: d, note: "  ", updatedAt: d).hasContent)
        #expect(BodyMeasurementEntry(recordedAt: d, note: "  ", updatedAt: d).note == nil)
        #expect(BodyMeasurementEntry(recordedAt: d, photoIds: ["p"], updatedAt: d).hasContent)
        #expect(BodyMeasurementEntry(recordedAt: d, armCm: 35, updatedAt: d).hasContent)
        let many = (0..<9).map { "p\($0)" }
        #expect(BodyMeasurementEntry(recordedAt: d, photoIds: many, updatedAt: d).photoIds.count
                == BodyMeasurementEntry.maxPhotos)
    }

    @Test("the trend skips entries without the site, in time order, with the change")
    func trend() {
        let entries = [
            entry(at(2026, 3, 15), waist: 82),
            entry(at(2026, 3, 1), waist: 84.5, arm: 34),
            entry(at(2026, 3, 8), arm: 34.5),
            entry(at(2026, 3, 22), waist: 81.2),
        ]
        let t = BodyMeasurementTrend.build(entries, site: .waist)
        #expect(t.points.map(\.cm) == [84.5, 82, 81.2])
        #expect(t.latest?.cm == 81.2)
        #expect(t.changeCm == -3.3)
        #expect(BodyMeasurementTrend.build(entries, site: .waist, since: at(2026, 3, 10)).points.count == 2)
        #expect(BodyMeasurementTrend.build(entries, site: .thigh).points.isEmpty)
        #expect(BodyMeasurementTrend.build([entries[0]], site: .waist).changeCm == nil)
    }

    @Test("the default site is the most measured one, waist on a tie or when empty")
    func defaultSite() {
        #expect(BodyMeasurementTrend.defaultSite([]) == .waist)
        let d = at(2026, 3, 1)
        #expect(BodyMeasurementTrend.defaultSite([entry(d, arm: 30), entry(d, arm: 31), entry(d, waist: 80)]) == .arm)
        #expect(BodyMeasurementTrend.defaultSite([entry(d, waist: 80, arm: 30)]) == .waist)
    }
}
