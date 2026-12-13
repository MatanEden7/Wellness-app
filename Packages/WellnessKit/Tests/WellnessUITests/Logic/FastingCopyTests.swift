import Foundation
import Testing
import WellnessModels
@testable import WellnessUI

@Suite("Intermittent fasting and measurements — copy")
struct FastingCopyTests {
    @Test("the notification names the fast's hours")
    func notificationCopy() {
        let text = FastingNotifications.copy(18)
        #expect(!text.title.isEmpty)
        #expect(text.body.contains("18"))
    }

    @Test("clock and labels: h:mm, presets by ratio, custom by name")
    func formats() {
        #expect(FastingFormat.clock(16 * 3600 + 5 * 60 + 59) == "16:05")
        #expect(FastingFormat.clock(0) == "0:00")
        #expect(FastingFormat.presetLabel(.sixteenEight) == "16:8")
        #expect(FastingFormat.presetLabel(.custom) != "custom")
    }

    @Test("every site has its own label, and the list summary skips missing sites")
    func measurementLabels() {
        let labels = BodyMeasurementSite.allCases.map(MeasurementFormat.site)
        #expect(Set(labels).count == BodyMeasurementSite.allCases.count)
        let d = Date(timeIntervalSince1970: 0)
        let e = BodyMeasurementEntry(recordedAt: d, waistCm: 80, armCm: 34.5, updatedAt: d)
        let summary = MeasurementFormat.summary(e)
        #expect(summary.contains(MeasurementFormat.site(.waist)))
        #expect(!summary.contains(MeasurementFormat.site(.chest)))
    }
}
