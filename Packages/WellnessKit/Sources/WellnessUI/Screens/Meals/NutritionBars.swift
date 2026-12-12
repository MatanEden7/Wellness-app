import SwiftUI
import WellnessDomain
import WellnessServices

/// Calories, protein, carbs and fat as four equal progress bars: eaten / target.
/// The Dashboard shows them full size; the Meals tab uses `.compact`, a 2×2 grid
/// that takes about half the height.
struct NutritionBars: View {
    enum Style { case regular, compact }

    @Environment(\.wellnessTheme) private var theme
    let shown: DisplayedMacros
    let targets: EffectiveTargets
    var style: Style = .regular
    /// `false` leaves the calories bar out (the parked calorie hero shows its own).
    var includesCalories = true

    private struct Bar: Identifiable {
        let id: String
        let label: String
        let current: Double
        let target: Double
        let unit: String
        let color: Color
    }

    private var bars: [Bar] {
        let g = String(localized: "grams", bundle: .module)
        var all = [
            Bar(id: "protein", label: String(localized: "protein", bundle: .module),
                current: Double(shown.protein), target: targets.protein, unit: g, color: theme.protein),
            Bar(id: "carbs", label: String(localized: "carbs", bundle: .module),
                current: Double(shown.carbs), target: targets.carbs, unit: g, color: theme.carbs),
            Bar(id: "fat", label: String(localized: "fat", bundle: .module),
                current: Double(shown.fat), target: targets.fat, unit: g, color: theme.fat),
        ]
        if includesCalories {
            all.insert(Bar(id: "kcal", label: String(localized: "calories", bundle: .module),
                           current: Double(shown.kcal), target: targets.kcal,
                           unit: String(localized: "kcal", bundle: .module), color: .green), at: 0)
        }
        return all
    }

    var body: some View {
        switch style {
        case .regular:
            VStack(spacing: 10) {
                ForEach(bars) { row($0) }
            }
        case .compact:
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                      spacing: 8) {
                ForEach(bars) { row($0) }
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private func row(_ bar: Bar) -> some View {
        let compact = style == .compact
        return VStack(spacing: compact ? 3 : 4) {
            // At accessibility text sizes the value goes under the label, so neither is cut off.
            let stacked = dynamicTypeSize.isAccessibilitySize
            let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
            layout {
                HStack(spacing: 4) {
                    Circle().fill(bar.color).frame(width: compact ? 6 : 8, height: compact ? 6 : 8)
                    Text(bar.label)
                        .lineLimit(stacked ? 2 : 1)
                }
                if !stacked { Spacer(minLength: 4) }
                Text(verbatim: withUnit("\(Int(bar.current))/\(Int(bar.target))", bar.unit))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(stacked ? 0.5 : 0.8)
            }
            .font(compact ? .caption2 : .caption)
            .foregroundStyle(.secondary)

            ProgressBar(fraction: bar.target > 0 ? bar.current / bar.target : 0, color: bar.color)
                .frame(height: compact ? 4 : 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(bar.label))
        .accessibilityValue(Text(verbatim: withUnit("\(Int(bar.current))/\(Int(bar.target))", bar.unit)))
    }
}

/// A capsule filled from the leading edge — right to left in Hebrew.
struct ProgressBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        Capsule()
            .fill(color.opacity(0.2))
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(color)
                        .frame(width: geo.size.width * min(max(fraction, 0), 1))
                }
            }
    }
}
