import WidgetKit
import SwiftUI
import WellnessModels
import WellnessServices

@main
struct WellnessWidgetBundle: WidgetBundle {
    init() {
        // The extension is its own process with its own defaults: pin the
        // release language here too so widgets match the app (ReleaseScope).
        ReleaseScope.enforceLanguage()
    }

    var body: some Widget {
        TodayWidget()
        NextUpWidget()
        WeekWidget()
        StreakWidget()
        LockScreenCalorieWidget()
        LockScreenNextEventWidget()
        LockScreenStreakWidget()
        // Pro (§25 H5): no families — so not in the gallery — while off or locked.
        TodayCustomWidget()
        MyStatsWidget()
        WorkoutLiveActivity()
        SleepLiveActivity()
    }
}
