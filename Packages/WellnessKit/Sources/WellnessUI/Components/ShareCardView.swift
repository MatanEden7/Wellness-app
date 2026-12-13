import CoreTransferable
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import WellnessDomain
import WellnessModels
import WellnessStores
import WellnessServices

/// L12: the picture that gets shared. Fixed width so the image looks the same on
/// every phone; adaptive colours, so it follows light or dark mode; laid out in the
/// reading direction. App name and tagline at the foot; no link, no account.
struct ShareCardView: View {
    let card: ShareCard
    /// Calories and weight appear only when switched on in the preview.
    var showsKcal = false
    var showsWeight = false
    /// Workouts and records; off while Workouts is hidden (L14).
    var showsWorkouts = true

    @Environment(\.wellnessTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    static let width: CGFloat = 340

    var body: some View {
        VStack(spacing: 18) {
            content
            Divider()
            VStack(spacing: 2) {
                Text("wellnessX", bundle: .module)
                    .font(.headline)
                    .foregroundStyle(theme.accent)
                Text("shareCardTagline", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: Self.width)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(
                    colors: [theme.accent.opacity(colorScheme == .dark ? 0.35 : 0.18),
                             theme.accent.opacity(colorScheme == .dark ? 0.12 : 0.05)],
                    startPoint: .top, endPoint: .bottom))
                .background(RoundedRectangle(cornerRadius: 24).fill(colorScheme == .dark ? Color.black : Color.white))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch card {
        case .week(let stats):
            Text("shareCardWeekTitle", bundle: .module)
                .font(.title2.bold())
            VStack(spacing: 10) {
                if showsWorkouts {
                    line("figure.strengthtraining.traditional",
                         Text("weeklySummaryWorkouts \(stats.workouts)", bundle: .module))
                }
                if showsWorkouts, stats.personalBests > 0 {
                    line("trophy.fill", Text("shareCardRecords \(stats.personalBests)", bundle: .module))
                }
                line("calendar", Text("shareCardLoggedDays \(stats.loggedDays)", bundle: .module))
                if showsKcal, let kcal = stats.averageKcal {
                    line("flame", Text("weeklySummaryKcal \(kcal.formatted(.number.grouping(.automatic)))",
                                       bundle: .module))
                }
                if showsWeight, let change = stats.weightChangeKg {
                    if abs(change) < 0.05 {
                        line("scalemass", Text("weeklySummaryWeightSteady", bundle: .module))
                    } else {
                        line("scalemass", Text("weeklySummaryWeight \(WeeklySummaryNotifier.signed(change))",
                                               bundle: .module))
                    }
                }
            }
        case .personalBest(let exercise, let detail):
            Image(systemName: "trophy.fill")
                .font(.system(size: 44))
                .foregroundStyle(.yellow)
            Text("newPersonalBest", bundle: .module)
                .font(.title2.bold())
            Text(verbatim: exercise)
                .font(.title3.weight(.semibold))
            if !detail.isEmpty {
                Text(verbatim: detail)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func line(_ icon: String, _ text: Text) -> some View {
        Label { text } icon: { Image(systemName: icon).foregroundStyle(theme.accent) }
            .font(.body.weight(.medium))
    }
}

/// The share preview: the card as it will look, the opt-in switches for calories and
/// weight (week card only), and the system share sheet with the rendered image.
struct ShareCardSheet: View {
    let card: ShareCard
    /// Hidden areas (L14): their lines and switches are left out of the card.
    var areas: AreaChoices = .allOn
    @State private var showsKcal = false
    @State private var showsWeight = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.locale) private var locale
    @Environment(\.wellnessTheme) private var theme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                cardView
                if case .week(let stats) = card,
                   (areas.meals && stats.averageKcal != nil) || (areas.bodyWeight && stats.weightChangeKg != nil) {
                    VStack(spacing: 0) {
                        if areas.meals, stats.averageKcal != nil {
                            Toggle(isOn: $showsKcal) { Text("shareCardIncludeKcal", bundle: .module) }
                                .frame(minHeight: 44)
                        }
                        if areas.bodyWeight, stats.weightChangeKg != nil {
                            Toggle(isOn: $showsWeight) { Text("shareCardIncludeWeight", bundle: .module) }
                                .frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, 16)
                    .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .frame(maxWidth: ShareCardView.width)
                }
                Text("shareCardPrivacyNote", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let rendered {
                    ShareLink(item: rendered.file, preview: SharePreview(previewTitle, image: rendered.image)) {
                        Label { Text("shareCardShare", bundle: .module) } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: ShareCardView.width)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .navigationTitle(Text(previewTitle))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("close", bundle: .module) }
            }
        }
    }

    private var cardView: ShareCardView {
        ShareCardView(card: card, showsKcal: showsKcal && areas.meals,
                      showsWeight: showsWeight && areas.bodyWeight, showsWorkouts: areas.workouts)
    }

    private var previewTitle: String {
        switch card {
        case .week: String(localized: "shareCardWeekTitle", bundle: .module)
        case .personalBest: String(localized: "newPersonalBest", bundle: .module)
        }
    }

    /// The card drawn off screen with this sheet's language, direction and mode: the
    /// PNG that is shared and the same picture for the share sheet's preview.
    @MainActor private var rendered: (file: ShareCardImage, image: Image)? {
        let renderer = ImageRenderer(content: cardView
            .environment(\.colorScheme, colorScheme)
            .environment(\.layoutDirection, layoutDirection)
            .environment(\.locale, locale)
            .environment(\.wellnessTheme, theme))
        renderer.scale = displayScale
        guard let cgImage = renderer.cgImage, let png = ShareCardImage.png(cgImage) else { return nil }
        return (ShareCardImage(png: png), Image(decorative: cgImage, scale: displayScale))
    }
}

/// The shared file: a PNG and nothing else (no link, no metadata of ours).
struct ShareCardImage: Transferable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
    }

    static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

/// One share card waiting to be shown (`sheet(item:)`).
struct ShareCardPresentation: Identifiable {
    let id = UUID()
    let card: ShareCard
}

/// Analytics' share button (L12): reads the last seven days and opens the preview.
struct ShareWeekButton: View {
    @Environment(\.areaChoices) private var areas
    @Environment(AnalyticsFeatureStore.self) private var analytics
    @Environment(WorkoutFeatureStore.self) private var workouts
    @State private var presented: ShareCardPresentation?
    @State private var isLoading = false

    var body: some View {
        Button {
            Task { await open() }
        } label: {
            Image(systemName: "square.and.arrow.up")
        }
        .disabled(isLoading)
        .accessibilityLabel(Text("shareWeek", bundle: .module))
        .sheet(item: $presented) { item in
            NavigationStack { ShareCardSheet(card: item.card, areas: areas) }
        }
    }

    private func open() async {
        isLoading = true
        defer { isLoading = false }
        let week = WeeklyShareStats.lastWeek(endingOn: Date())
        guard let snapshot = await analytics.snapshot(in: week, exercises: workouts.allExercises) else { return }
        let sessions = await workouts.allSessions()
        presented = ShareCardPresentation(card: .week(
            WeeklyShareStats.compute(snapshot: snapshot, sessions: sessions, week: week)))
    }
}
