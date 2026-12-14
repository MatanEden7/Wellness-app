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
        HomeKindSettingsWidget<CaloriesKind, HomeGoalWidgetSettings>()
        HomeKindSettingsWidget<ProteinKind, HomeGoalWidgetSettings>()
        HomeKindSettingsWidget<CarbsKind, HomeGoalWidgetSettings>()
        HomeKindSettingsWidget<FatKind, HomeGoalWidgetSettings>()
        HomeKindSettingsWidget<WaterKind, HomeGoalWidgetSettings>()
        HomeKindWidget<TodayScheduleKind>()
        HomeKindWidget<NextWorkoutKind>()
        HomeKindWidget<FastTimerKind>()
        HomeKindSettingsWidget<TodayWorkoutsKind, HomeTrendWidgetSettings>()
        HomeKindWidget<StreakKind>()
        HomeKindSettingsWidget<SleepKind, HomeTrendWidgetSettings>()
        HomeKindWidget<LastNightKind>()
        HomeKindSettingsWidget<WeightKind, HomeTrendWidgetSettings>()
        HomeKindWidget<WeightTrendKind>()
        HomeKindWidget<StepsKind>()
        HomeKindWidget<ActiveEnergyKind>()
        HomeKindWidget<HeartRateKind>()
        HomeKindWidget<InsightsKind>()
        HomeKindWidget<QuickLogKind>()
        HomeKindWidget<NutritionKind>()
        FavoriteMealsWidget()
        TodayStandByWidget()
        // Controls (iOS 18): compiled in by one build setting, WELLNESS_WIDGET_CONTROLS=YES
        // (`WidgetControlsGate`, docs/RELEASE.md) — a bundle takes `if` only for #available.
        #if WELLNESS_CONTROLS
        WaterControl()
        LogMealControl()
        LogFavoriteMealControl()
        #endif
        #if WELLNESS_FAST_CONTROL
        FastControl()
        #endif
        WorkoutLiveActivity()
        FastingLiveActivity()
        SleepLiveActivity()
    }
}
