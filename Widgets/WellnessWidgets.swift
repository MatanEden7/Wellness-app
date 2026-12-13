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
        // Every Home widget on the Home Screen, key ones on the Lock Screen (§25);
        // no families — not in the gallery — while `showsHomeEditor` is off.
        HomeKindWidget<CaloriesKind>()
        HomeKindWidget<ProteinKind>()
        HomeKindWidget<CarbsKind>()
        HomeKindWidget<FatKind>()
        HomeKindWidget<WaterKind>()
        HomeKindWidget<TodayScheduleKind>()
        HomeKindWidget<NextWorkoutKind>()
        HomeKindWidget<FastTimerKind>()
        HomeKindWidget<TodayWorkoutsKind>()
        HomeKindWidget<StreakKind>()
        HomeKindWidget<SleepKind>()
        HomeKindWidget<LastNightKind>()
        HomeKindWidget<WeightKind>()
        HomeKindWidget<WeightTrendKind>()
        HomeKindWidget<StepsKind>()
        HomeKindWidget<ActiveEnergyKind>()
        HomeKindWidget<HeartRateKind>()
        HomeKindWidget<InsightsKind>()
        HomeKindWidget<QuickLogKind>()
        WorkoutLiveActivity()
        SleepLiveActivity()
    }
}
