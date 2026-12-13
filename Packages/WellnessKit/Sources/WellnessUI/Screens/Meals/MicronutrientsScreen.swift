import SwiftUI
import WellnessCatalog
import WellnessDomain
import WellnessModels
import WellnessStores

/// Builds the vitamins-and-minerals report for a set of meals from the profile's
/// age and sex. Shared by the Meals summary card and the detail screen so the two
/// can never disagree.
@MainActor
enum MicronutrientReporting {
    static func report(meals: [Meal], profile: UserProfile?) -> MicronutrientReport {
        let targets = MicronutrientTargets.targets(
            ageYears: profile?.ageYears ?? 30, sex: profile?.sex ?? "other"
        )
        // Average over the days that actually have meals logged, so one logged day
        // in Week mode isn't spread across seven.
        let days = Set(meals.map(\.date)).count
        return MicronutrientIntake.report(
            items: meals.flatMap(\.items), days: days, targets: targets
        ) { Catalog.micronutrients(forFoodId: $0) }
    }
}

// MARK: - Summary card (Meals screen)

struct MicronutrientSummaryCard: View {
    let report: MicronutrientReport

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text("micronutrientsTitle", bundle: .module).font(.subheadline.bold())
            } icon: {
                Image(systemName: "pills").foregroundStyle(.tint)
            }
            if report.isEmpty {
                Text("micronutrientsNoData", bundle: .module)
                    .font(.caption).foregroundStyle(.secondary)
            } else if report.hasNoData {
                Text("micronutrientsNoCoverage", bundle: .module)
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                if !report.low.isEmpty {
                    line("micronutrientsNeedMore", report.low, color: .orange)
                }
                if !report.over.isEmpty {
                    line("micronutrientsOver", report.over, color: .red)
                }
                if !report.aboveNeed.isEmpty {
                    line("micronutrientsAboveNeed", report.aboveNeed, color: .gray)
                }
                if report.low.isEmpty && report.over.isEmpty {
                    Label {
                        Text("micronutrientsAllGood", bundle: .module)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .font(.caption)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(.green)
                    Text("micronutrientsPerfectCount \(report.perfect.count) \(report.rows.count)", bundle: .module)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("meals.micronutrients.summary")
    }

    /// "Need more: Vitamin D, Iron, Calcium +2"
    private func line(_ title: LocalizedStringKey, _ rows: [MicronutrientRow], color: Color) -> some View {
        let names = rows.prefix(3).map { String(localized: String.LocalizationValue($0.nutrient.nameKey), bundle: .module) }
        let extra = rows.count > 3 ? " +\(rows.count - 3)" : ""
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            (Text(title, bundle: .module).bold() + Text(verbatim: ": " + names.joined(separator: ", ") + extra))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Detail screen

struct MicronutrientsScreen: View {
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(ProfileFeatureStore.self) private var profileStore
    let meals: [Meal]
    let isWeek: Bool

    private var report: MicronutrientReport {
        MicronutrientReporting.report(meals: meals, profile: profileStore.profile)
    }

    /// Catalog foods the user can actually eat (diet and allergens respected).
    private var candidateFoods: [FoodItem] {
        guard let profile = profileStore.profile else { return mealStore.foods }
        return mealStore.foods.filter { ProfileFit.foodFits($0, profile) }
    }

    var body: some View {
        let report = report
        let foods = candidateFoods
        List {
            if report.isEmpty {
                Section {
                    Text("micronutrientsNoData", bundle: .module).foregroundStyle(.secondary)
                }
            } else {
                Section {
                    MicronutrientSummaryCard(report: report)
                    if isWeek {
                        Text("micronutrientsPerDayAvg", bundle: .module)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(report.hasNoData ? [] : Micronutrient.Kind.allCases, id: \.self) { kind in
                    Section {
                        ForEach(report.rows.filter { $0.nutrient.kind == kind }) { row in
                            MicronutrientRowView(
                                row: row,
                                sources: row.status == .low
                                    ? MicronutrientIntake.topSources(of: row.nutrient, among: foods) { Catalog.micronutrients(forFoodId: $0) }
                                    : []
                            )
                        }
                    } header: {
                        Text(kind == .vitamin ? "micronutrientsVitamins" : "micronutrientsMinerals", bundle: .module)
                    }
                }
            }

            Section {
                if !report.isEmpty, !report.hasNoData, report.coverage < 0.995 {
                    Text("micronutrientsCoverage \(Int((report.coverage * 100).rounded()))", bundle: .module)
                }
                if !report.isEmpty, report.itemsWithoutData > 0 {
                    Text("micronutrientsItemsWithoutData \(report.itemsWithoutData)", bundle: .module)
                }
                if !report.isEmpty, !report.hasNoData {
                    Text("micronutrientsSource \(Int((report.referenceShare * 100).rounded()))", bundle: .module)
                }
                Text("micronutrientsLegend", bundle: .module)
                Text("micronutrientsGoalsNote", bundle: .module)
                Text("micronutrientsDisclaimer", bundle: .module)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .navigationTitle(Text("micronutrientsTitle", bundle: .module))
        .themedScreen()
        .task { await mealStore.loadFoods() }
    }
}

private struct MicronutrientRowView: View {
    let row: MicronutrientRow
    let sources: [FoodItem]

    private var color: Color {
        switch row.status {
        case .low: .orange
        case .onTrack: .teal
        case .perfect: .green
        case .aboveNeed: .secondary
        case .overLimit: .red
        }
    }

    private var statusKey: LocalizedStringKey {
        switch row.status {
        case .low: "micronutrientsStatusLow"
        case .onTrack: "micronutrientsStatusOk"
        case .perfect: "micronutrientsStatusPerfect"
        case .aboveNeed: "micronutrientsStatusAbove"
        case .overLimit: "micronutrientsStatusOver"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(LocalizedStringKey(row.nutrient.nameKey), bundle: .module)
                Spacer()
                Text(amountText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ProgressView(value: min(max(row.fraction, 0), 1))
                    .tint(color)
                Text(statusKey, bundle: .module)
                    .font(.caption2.bold())
                    .foregroundStyle(color)
            }
            if let limit = row.target.upperLimit {
                upperLimitText(limit)
                    .font(.caption)
                    .foregroundStyle(row.status == .overLimit ? Color.red : Color.secondary)
            }
            if !sources.isEmpty {
                Text("micronutrientsTry \(sources.map(\.name).joined(separator: ", "))", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("micronutrient.\(row.nutrient.rawValue)")
    }

    /// "Upper limit: 45 mg". Vitamin A's limit counts preformed retinol only, so
    /// that row also says how much of the intake counts toward it.
    private func upperLimitText(_ limit: Double) -> Text {
        let unit = String(localized: String.LocalizationValue(row.nutrient.unit.labelKey), bundle: .module)
        let limitText = "\(micronutrientNumber(limit)) \(unit)"
        if row.nutrient == .vitaminA {
            let counted = "\(micronutrientNumber(row.amountTowardLimit)) \(unit)"
            return Text("micronutrientsUpperLimitPreformed \(limitText) \(counted)", bundle: .module)
        }
        return Text("micronutrientsUpperLimit \(limitText)", bundle: .module)
    }

    /// "320 / 1,000 mg", or "2,900 / max 2,300 mg" for a ceiling such as sodium.
    private var amountText: String {
        let unit = String(localized: String.LocalizationValue(row.nutrient.unit.labelKey), bundle: .module)
        let target = micronutrientNumber(row.target.daily)
        let goal = row.target.isCeiling
            ? "\(String(localized: "micronutrientsMax", bundle: .module)) \(target)"
            : target
        return "\(micronutrientNumber(row.amount)) / \(goal) \(unit)"
    }
}

/// Whole numbers once they're big enough to read as whole; one or two decimals
/// for the small ones (B12 is 2.4 µg a day).
func micronutrientNumber(_ value: Double) -> String {
    let digits = value >= 100 ? 0 : value >= 10 ? 1 : 2
    return value.formatted(.number.precision(.fractionLength(0...digits)))
}

extension Micronutrient {
    var nameKey: String {
        switch self {
        case .vitaminA: "nutrientVitaminA"
        case .vitaminC: "nutrientVitaminC"
        case .vitaminD: "nutrientVitaminD"
        case .vitaminE: "nutrientVitaminE"
        case .vitaminK: "nutrientVitaminK"
        case .vitaminB6: "nutrientVitaminB6"
        case .vitaminB12: "nutrientVitaminB12"
        case .folate: "nutrientFolate"
        case .calcium: "nutrientCalcium"
        case .iron: "nutrientIron"
        case .magnesium: "nutrientMagnesium"
        case .zinc: "nutrientZinc"
        case .potassium: "nutrientPotassium"
        case .sodium: "nutrientSodium"
        }
    }
}

extension Micronutrient.Unit {
    var labelKey: String { self == .mg ? "unitMilligrams" : "unitMicrograms" }
}
