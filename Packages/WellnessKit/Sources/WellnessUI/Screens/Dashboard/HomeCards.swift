import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores
import WellnessWidgetsUI

// The gallery cards of Custom Home (F6 H2, `docs/FEATURE_BRIEFS.md` §25). Each is a
// small summary card that reads an existing store; centered like every Home summary
// card (docs/UI_ALIGNMENT.md). `size` is the size it is drawn at (small = half width).

/// A widget's title and icon, for the gallery, VoiceOver and the cards themselves
/// (the shared widget catalog, `WellnessWidgetsUI`).
enum HomeCardCopy {
    static func title(_ kind: HomeCardKind) -> String { HomeWidgetCopy.title(kind) }
    static func icon(_ kind: HomeCardKind) -> String { HomeWidgetCopy.icon(kind) }
}

extension View {
    /// The look every Home card shares: full width of its slot, padded, on the surface.
    func homeCardStyle(_ theme: WellnessTheme) -> some View {
        frame(maxWidth: .infinity)
            .padding()
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Centered card title with its icon.
private struct HomeCardTitle: View {
    let kind: HomeCardKind
    var color: Color = .secondary

    var body: some View {
        Label {
            Text(HomeCardCopy.title(kind)).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: HomeCardCopy.icon(kind)).foregroundStyle(color)
        }
    }
}

// MARK: - Macro rings

struct MacroRingsCard: View {
    @Environment(\.wellnessTheme) private var theme
    let shown: DisplayedMacros
    let targets: EffectiveTargets
    let size: HomeCardSize

    private struct Ring: Identifiable {
        let id: String
        let label: String
        let value: Int
        let target: Double
        let color: Color
        var progress: Double { target > 0 ? min(Double(value) / target, 1) : 0 }
    }

    private var rings: [Ring] {
        [
            Ring(id: "kcal", label: String(localized: "calories", bundle: .module), value: shown.kcal,
                 target: targets.kcal, color: .green),
            Ring(id: "protein", label: String(localized: "protein", bundle: .module), value: shown.protein,
                 target: targets.protein, color: theme.protein),
            Ring(id: "carbs", label: String(localized: "carbs", bundle: .module), value: shown.carbs,
                 target: targets.carbs, color: theme.carbs),
            Ring(id: "fat", label: String(localized: "fat", bundle: .module), value: shown.fat,
                 target: targets.fat, color: theme.fat),
        ]
    }

    var body: some View {
        VStack(spacing: 10) {
            HomeCardTitle(kind: .macroRings, color: .green)
            if size == .small {
                ring(rings[0], diameter: 64, showsValue: true)
            } else {
                HStack(spacing: 8) {
                    ForEach(rings) { ring($0, diameter: size == .large ? 64 : 44, showsValue: size == .large) }
                }
            }
        }
        .homeCardStyle(theme)
    }

    private func ring(_ r: Ring, diameter: CGFloat, showsValue: Bool) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(r.color.opacity(0.2), lineWidth: 6)
                Circle().trim(from: 0, to: r.progress)
                    .stroke(r.color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(r.progress, format: .percent.precision(.fractionLength(0)))
                    .font(.caption2.monospacedDigit())
            }
            .frame(width: diameter, height: diameter)
            Text(r.label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            if showsValue {
                Text("homeValueOfTarget \(r.value) \(Int(r.target.rounded()))", bundle: .module)
                    .font(.caption2.monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Quick log

/// One-tap logging buttons, the quick-log widget's content: a meal, a glass of water,
/// a weigh-in — only the ones whose area or feature is on. `compact` (a third of a
/// row): icons only, each still named for VoiceOver.
struct QuickLogButtons: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(\.areaChoices) private var areas
    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(WaterFeatureStore.self) private var waterStore: WaterFeatureStore?
    @AppStorage(Preferences.waterTrackingEnabledKey) private var waterEnabled = false
    var compact = false
    var onLogWeight: () -> Void = {}

    var body: some View {
        HStack(spacing: compact ? 6 : 10) {
            if areas.meals {
                NavigationLink(value: AppRoute.mealEdit(id: nil)) {
                    tile("homeLogMeal", "fork.knife", theme.accent)
                }
                .accessibilityIdentifier("home.quickLog.meal")
            }
            if laterFeatures.showsWater(enabledByUser: waterEnabled), let waterStore {
                Button {
                    Task { await waterStore.addGlass() }
                } label: {
                    tile("homeLogWater", "drop.fill", .cyan)
                }
                .disabled(!waterStore.canAdd)
                .accessibilityIdentifier("home.quickLog.water")
            }
            if areas.bodyWeight {
                Button(action: onLogWeight) {
                    tile("homeLogWeight", "scalemass", theme.weight)
                }
                .accessibilityIdentifier("home.quickLog.weight")
            }
        }
        .buttonStyle(.plain)
    }

    private func tile(_ key: String, _ icon: String, _ color: Color) -> some View {
        let title = String(localized: String.LocalizationValue(key), bundle: .module)
        return VStack(spacing: 4) {
            Image(systemName: icon).font(compact ? .body : .title3).foregroundStyle(color)
            if !compact {
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36)
        .padding(.vertical, compact ? 4 : 8)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Cards that can draw nothing

/// What decides whether a card's content draws anything. Some of today's cards hide
/// themselves (no profile yet, Health with no data and no connect offer, no insight
/// and not learning); in edit mode such a card gets a placeholder line, never an
/// empty box. Cards whose area or feature is off never get here: `HomeLayout`
/// filters them out.
struct HomeCardFacts: Equatable {
    var hasProfile: Bool
    var healthHasData: Bool
    var healthConnectOffered: Bool
    var insightsShown: Bool

    func drawsNothing(_ kind: HomeCardKind) -> Bool {
        switch kind {
        case .nutrition, .macroRings: !hasProfile
        case .health: !healthHasData && !healthConnectOffered
        case .insightsCard: !insightsShown
        default: false
        }
    }
}

/// A card with nothing to draw yet, as edit mode shows it: its title and one line.
struct EmptyHomeCardPlaceholder: View {
    @Environment(\.wellnessTheme) private var theme
    let kind: HomeCardKind

    var body: some View {
        VStack(spacing: 4) {
            HomeCardTitle(kind: kind)
            Text("homeCardNothingYet", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .homeCardStyle(theme)
    }
}

// MARK: - A locked Pro card

/// A Pro widget while the user has no Pro: its title with the Pro badge, in the
/// widget container; tapping opens the paywall. Never an empty box.
struct LockedHomeCard: View {
    let kind: HomeCardKind
    let feature: ProFeature
    var width: HomeWidgetWidth = .full

    var body: some View {
        ProLockedEntry(feature: feature) {
            Label(HomeCardCopy.title(kind), systemImage: HomeCardCopy.icon(kind))
                .font(width == .third ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .lineLimit(2)
        }
        .frame(maxHeight: .infinity)
        .frame(minHeight: HomeWidgetMetrics.regularHeight - 2 * HomeWidgetMetrics.padding(width))
        .homeWidgetContainer(width: width)
    }
}
