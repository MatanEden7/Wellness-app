import AppIntents
import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices

// "ארוחות מועדפות" (§25, free): the user's top favourite / most-logged meal templates,
// each logged in one tap. The tap is queued (`WidgetActionQueue`) with the meal's
// numbers, so today's calories move at once; the app logs it from the template when it
// next opens (`WidgetActionInbox`, idempotent). Also a Control Center control that logs
// one chosen meal.

// MARK: - The meal as an App Intent value

struct FavoriteMealEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Favourite meal"
    static let defaultQuery = FavoriteMealQuery()

    let id: String
    let name: String
    let kcal: Int

    init(id: String, name: String, kcal: Int) {
        self.id = id; self.name = name; self.kcal = kcal
    }

    init(_ meal: WidgetFavoriteMeal) {
        self.init(id: meal.id, name: meal.name, kcal: Int(meal.kcal.rounded()))
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(kcal) kcal")
    }
}

struct FavoriteMealQuery: EntityQuery {
    private var meals: [FavoriteMealEntity] {
        (WidgetSnapshotStore.loadResolved(at: .now)?.favoriteMeals ?? []).map(FavoriteMealEntity.init)
    }

    func entities(for identifiers: [FavoriteMealEntity.ID]) async throws -> [FavoriteMealEntity] {
        meals.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [FavoriteMealEntity] { meals }
}

/// Logs one favourite meal: queued for the app, counted in the widgets at once.
struct LogFavoriteMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a favourite meal"
    static let isDiscoverable = false

    @Parameter(title: "Meal")
    var meal: FavoriteMealEntity

    init() {}

    init(meal: FavoriteMealEntity) {
        self.meal = meal
    }

    func perform() async throws -> some IntentResult {
        if WidgetIntentHandler.logFavoriteMeal(id: meal.id, at: .now) {
            WidgetReloader.reload(after: .logMeal(templateId: meal.id, kcal: 0, protein: 0, carbs: 0, fat: 0))
        }
        return .result()
    }
}

// MARK: - Widget

struct FavoriteMealsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct FavoriteMealsProvider: TimelineProvider {
    func placeholder(in context: Context) -> FavoriteMealsEntry { FavoriteMealsEntry(date: .now, snapshot: .sampleFavorites) }

    func getSnapshot(in context: Context, completion: @escaping (FavoriteMealsEntry) -> Void) {
        let stored = WidgetSnapshotStore.loadResolved(at: .now)
        completion(FavoriteMealsEntry(date: .now, snapshot: stored ?? (context.isPreview ? .sampleFavorites : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FavoriteMealsEntry>) -> Void) {
        // Shared with StandBy "Today": its fast goal, next workout and stale moment too.
        let now = Date.now
        let dates = WidgetTimelinePolicy.entryDates(snapshot: WidgetSnapshotStore.load(), from: now,
                                                    fastGoal: true, events: true, staleness: true)
        let entries = zip(dates, WidgetSnapshotStore.loadResolved(at: dates)).map(FavoriteMealsEntry.init)
        completion(Timeline(entries: entries, policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now))))
    }
}

struct FavoriteMealsWidget: Widget {
    static let kind = "Home.favoriteMeals"
    var allFamilies = false

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FavoriteMealsProvider()) { entry in
            FavoriteMealsView(snapshot: entry.snapshot)
                .widgetURL(WellnessDeepLink.meals.url)
                .widgetTypeCap()
                .containerBackground(for: .widget) { HomeWidgetBackground() }
        }
        .configurationDisplayName("Favourite meals")
        .description("Log a favourite meal in one tap.")
        .supportedFamilies(allFamilies ? [.systemMedium, .systemLarge] : galleryFamilies(Self.kind))
    }
}

struct FavoriteMealsView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.locale) private var locale
    let snapshot: WidgetSnapshot?

    private var accent: Color { HomeScreenWidgetKind.calories.accent }
    private var limit: Int { family == .systemLarge ? WidgetSnapshotBuilder.maxFavoriteMeals : 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 10 : 6) {
            header
            if let s = snapshot, s.shows(.meals) {
                let meals = Array((s.favoriteMeals ?? []).prefix(limit))
                if meals.isEmpty {
                    note("Mark a meal template as a favourite in the app")
                } else {
                    ForEach(meals) { row($0) }
                }
            } else if snapshot == nil {
                note("Open the app to get started")
            } else {
                note("Turned off in What to show")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
                .widgetAccentable()
            Text("Favourite meals").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            if let s = snapshot, s.shows(.meals), s.kcalGoal > 0 {
                // Today so far, taps included: the number moves as soon as one is logged.
                Text("\(Int(s.todayKcal.rounded())) / \(Int(s.kcalGoal.rounded()))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityLabel(Text(WidgetSpeech.value(
                        s.todayKcal.rounded(), goal: s.kcalGoal.rounded(), unit: .calories, locale: locale)))
            }
        }
    }

    private func row(_ meal: WidgetFavoriteMeal) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(meal.name).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
                Text("\(Int(meal.kcal.rounded())) kcal").font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(intent: LogFavoriteMealIntent(meal: FavoriteMealEntity(meal))) {
                Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Log \(meal.name)"))
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.8)
    }
}

// MARK: - Control (Control Center, Action button)

struct FavoriteMealControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Favourite meal"
    static let isDiscoverable = false

    @Parameter(title: "Meal")
    var meal: FavoriteMealEntity?

    init() {}
}

struct LogFavoriteMealControl: ControlWidget {
    static let kind = "Control.logFavoriteMeal"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, intent: FavoriteMealControlConfiguration.self) { configuration in
            ControlWidgetButton(action: LogFavoriteMealIntent(
                meal: configuration.meal ?? FavoriteMealEntity(id: "", name: "", kcal: 0))) {
                Label {
                    Text(configuration.meal?.name ?? String(localized: "Log a favourite meal"))
                } icon: {
                    Image(systemName: "star.fill")
                }
            }
        }
        .displayName("Log a favourite meal")
        .description("Logs the meal you pick, without opening the app.")
        .promptsForUserConfiguration()
    }
}

extension WidgetSnapshot {
    static var sampleFavorites: WidgetSnapshot {
        var s = WidgetSnapshot.sample
        s.favoriteMeals = [
            WidgetFavoriteMeal(id: "s1", name: String(localized: "Oatmeal with fruit"), kcal: 420),
            WidgetFavoriteMeal(id: "s2", name: String(localized: "Chicken and rice"), kcal: 610),
            WidgetFavoriteMeal(id: "s3", name: String(localized: "Greek salad"), kcal: 350),
            WidgetFavoriteMeal(id: "s4", name: String(localized: "Protein shake"), kcal: 240),
        ]
        return s
    }
}

#Preview("Favourite meals · medium", as: .systemMedium) {
    FavoriteMealsWidget(allFamilies: true)
} timeline: { FavoriteMealsEntry(date: .now, snapshot: .sampleFavorites) }

#Preview("Favourite meals · large", as: .systemLarge) {
    FavoriteMealsWidget(allFamilies: true)
} timeline: { FavoriteMealsEntry(date: .now, snapshot: .sampleFavorites) }
