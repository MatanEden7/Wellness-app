import SwiftUI
import WidgetKit
import WellnessModels
import WellnessServices
import WellnessWidgetsUI

/// The favourite meals widget (§25): today's calories, then up to 3 (medium) or 5
/// (large) favourites, each with its log button (`logButton`, the extension's App Intent).
public struct FavoriteMealsView<LogButton: View>: View {
    @Environment(\.locale) private var locale
    @Environment(\.extensionStrings) private var strings
    let snapshot: WidgetSnapshot?
    let large: Bool
    let logButton: (WidgetFavoriteMeal) -> LogButton

    public init(snapshot: WidgetSnapshot?, large: Bool, @ViewBuilder logButton: @escaping (WidgetFavoriteMeal) -> LogButton) {
        self.snapshot = snapshot; self.large = large; self.logButton = logButton
    }

    public static var accent: Color { HomeWidgetPalette.defaultAccent(HomeCardKind.calories.category) }
    private var limit: Int { large ? WidgetSnapshotBuilder.maxFavoriteMeals : 3 }

    public var body: some View {
        VStack(alignment: .leading, spacing: large ? 10 : 6) {
            header
            if let s = snapshot, s.shows(.meals) {
                let meals = Array((s.favoriteMeals ?? []).prefix(limit))
                if meals.isEmpty {
                    note("Mark a meal template as a favourite in the app")
                } else {
                    // As many as fit: large text on a small phone leaves room for fewer.
                    ViewThatFits(in: .vertical) {
                        ForEach(Array(stride(from: meals.count, through: 1, by: -1)), id: \.self) { count in
                            VStack(alignment: .leading, spacing: large ? 10 : 6) {
                                ForEach(meals.prefix(count)) { row($0) }
                            }
                        }
                    }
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
                .foregroundStyle(Self.accent)
                .widgetAccentable()
            Text("Favourite meals", bundle: strings).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            if let s = snapshot, s.shows(.meals), s.kcalGoal > 0 {
                // Today so far, taps included: the number moves as soon as one is logged.
                Text(verbatim: "\(Int(s.todayKcal.rounded())) / \(Int(s.kcalGoal.rounded()))")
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
                Text(verbatim: meal.name).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
                Text("\(Int(meal.kcal.rounded())) kcal", bundle: strings)
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            logButton(meal)
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text, bundle: strings).font(.caption).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.8)
    }
}
