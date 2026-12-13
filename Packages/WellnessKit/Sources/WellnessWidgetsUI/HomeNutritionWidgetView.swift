import SwiftUI
import WellnessServices
import WidgetKit

/// The calories & macros card drawn as a widget (iOS Home Screen medium / large, or
/// any full-width host): calories with its goal and bar, then protein, carbs and fat
/// as labelled bars — the layout of Home's nutrition card in widget style. Big adds
/// each macro's "of X" and the 7-day calorie trend. Honours
/// `homeWidgetIsWidgetKitHost` like `HomeWidgetView`.
public struct HomeNutritionWidgetView: View {
    @Environment(\.homeWidgetPalette) private var palette
    @Environment(\.locale) private var locale
    @Environment(\.homeWidgetIsWidgetKitHost) private var inWidgetKit
    @Environment(\.widgetRenderingMode) private var renderingMode

    let reading: HomeNutritionReading
    let big: Bool

    public init(reading: HomeNutritionReading, big: Bool = false) {
        self.reading = reading
        self.big = big
    }

    public var body: some View {
        let stack = VStack(alignment: .leading, spacing: big ? 10 : 6) {
            HomeWidgetHeader(kind: .nutrition, accent: palette.accent(.calories))
            if let empty = reading.empty {
                Spacer(minLength: 0)
                Text(HomeWidgetCopy.emptyMessage(empty))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            } else {
                ViewThatFits(in: .vertical) {
                    full
                    compact
                }
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilitySummary))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        if inWidgetKit {
            stack
        } else {
            stack
                .frame(height: (big ? HomeWidgetMetrics.bigHeight : HomeWidgetMetrics.regularHeight)
                       - 2 * HomeWidgetMetrics.padding(.full))
                .homeWidgetContainer(width: .full)
        }
    }

    /// Calories line and bar, the three macro bars side by side (big: with "of X"
    /// and the trend line).
    private var full: some View {
        VStack(alignment: .leading, spacing: big ? 12 : 6) {
            caloriesBlock
            HStack(alignment: .top, spacing: 12) {
                ForEach(reading.macros, id: \.kind) { macro in
                    macroColumn(macro.kind, macro.reading, showsGoal: big)
                }
            }
            if big, reading.calories.hasTrend {
                HomeWidgetSparkline(values: reading.calories.trend, color: palette.accent(.calories))
                    .frame(minHeight: 30, maxHeight: 60)
            }
        }
    }

    /// When space is short: calories, then the macros as one line of numbers.
    private var compact: some View {
        VStack(alignment: .leading, spacing: 4) {
            caloriesBlock
            HStack(spacing: 10) {
                ForEach(reading.macros, id: \.kind) { macro in
                    HStack(spacing: 3) {
                        Circle().fill(palette.accent(macro.kind.category)).frame(width: 6, height: 6)
                        Text(format(macro.reading.value) + unit(macro.reading))
                            .monospacedDigit()
                    }
                }
            }
            .font(.caption2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    private var caloriesBlock: some View {
        let kcal = reading.calories
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(format(kcal.value))
                    .font(.system(big ? .title : .title3, design: .rounded).bold())
                    .monospacedDigit()
                    .widgetAccentable()
                if let unit = HomeWidgetCopy.unit(kcal.unit, value: kcal.value) {
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if let goal = kcal.goal {
                    Text(String(localized: "widgetOfGoal \(format(goal))", bundle: .module))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            bar(kcal.progress, accent: palette.accent(.calories), height: big ? 8 : 6)
        }
    }

    private func macroColumn(_ kind: HomeCardKind, _ r: HomeWidgetReading, showsGoal: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(HomeWidgetCopy.title(kind))
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(format(r.value) + unit(r))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
            bar(r.progress, accent: palette.accent(kind.category), height: 4)
            if showsGoal, let goal = r.goal {
                Text(String(localized: "widgetOfGoal \(format(goal))", bundle: .module))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bar(_ progress: Double?, accent: Color, height: CGFloat) -> some View {
        Capsule()
            .fill(renderingMode == .fullColor ? AnyShapeStyle(accent.opacity(0.2)) : AnyShapeStyle(.primary.opacity(0.15)))
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(accent)
                        .frame(width: geo.size.width * (progress ?? 0))
                        .widgetAccentable()
                }
            }
            .accessibilityHidden(true)
    }

    private func unit(_ r: HomeWidgetReading) -> String {
        HomeWidgetCopy.unit(r.unit, value: r.value).map { " " + $0 } ?? ""
    }

    private func format(_ value: Double?) -> String {
        (value ?? 0).formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    private var accessibilitySummary: String {
        var parts = [HomeWidgetCopy.title(.nutrition)]
        if let empty = reading.empty { return (parts + [HomeWidgetCopy.emptyMessage(empty)]).joined(separator: ", ") }
        for (kind, r) in [(HomeCardKind.calories, reading.calories)] + reading.macros {
            var part = HomeWidgetCopy.title(kind) + " " + format(r.value) + unit(r)
            if let goal = r.goal { part += " " + String(localized: "widgetOfGoal \(format(goal))", bundle: .module) }
            parts.append(part)
        }
        return parts.joined(separator: ", ")
    }
}
