import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessServices

@Suite("App reset — Delete all my data (FR-E)")
struct AppResetTests {
    @Test("the shipped build has one delete button")
    func oneButton() {
        #expect(!ReleaseScope.separateDeleteButtons)
    }

    @Test("every stored setting goes, so the next screen is onboarding")
    func clearsEverything() {
        let d = TestDefaults.make()
        let widgets = TestDefaults.make()
        Preferences(defaults: d).micronutrientsEnabled = true
        SetupFlags.markSetupComplete(d)
        d.set("week", forKey: "global_timeframe_mode")
        d.set("dark", forKey: "appearance_mode")
        d.set(["x": 1.0], forKey: "insight_dismissals")
        WidgetSnapshotStore.save(WidgetSnapshot(todayKcal: 500, updatedAt: Date(timeIntervalSince1970: 0)), defaults: widgets)
        #expect(WidgetSnapshotStore.load(defaults: widgets) != nil)

        AppReset.clearSettings(d, widgetDefaults: widgets)

        #expect(!SetupFlags.isSetupComplete(d))
        #expect(!Preferences(defaults: d).micronutrientsEnabled)
        #expect(d.object(forKey: "global_timeframe_mode") == nil)
        #expect(d.object(forKey: "appearance_mode") == nil)
        #expect(d.object(forKey: "insight_dismissals") == nil)
        #expect(WidgetSnapshotStore.load(defaults: widgets) == nil)
    }

    @Test("the pinned interface language survives the reset")
    func keepsLanguage() {
        let d = TestDefaults.make()
        d.set(["he"], forKey: "AppleLanguages")
        AppReset.clearSettings(d, widgetDefaults: TestDefaults.make())
        #expect((d.array(forKey: "AppleLanguages") as? [String])?.first == "he")
    }
}
