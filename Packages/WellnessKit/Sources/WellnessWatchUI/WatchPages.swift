import SwiftUI
import WellnessModels

// The Watch app's pages (the Digital Crown scrolls between them): calories with the
// favourite meals, water, the fast, the next workout. Buttons call `send`; the app sends
// the tap to the iPhone (`WatchLink`).

/// "Updated 14:05" — and the stale hint after 6 hours without the iPhone.
public struct UpdatedLine: View {
    @Environment(\.watchStrings) private var strings
    @Environment(\.locale) private var locale
    let glance: WatchGlance
    let now: Date

    public init(glance: WatchGlance, now: Date) { self.glance = glance; self.now = now }

    public var body: some View {
        Group {
            if glance.isStale(at: now) {
                // One line, else "Not up to date" (a long word would break mid-word).
                ViewThatFits(in: .horizontal) {
                    Text("Open the app to update", bundle: strings).lineLimit(1)
                    Text("Not up to date", bundle: strings).lineLimit(1)
                    Text("Not up to date", bundle: strings).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Updated \(glance.updatedAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))",
                     bundle: strings)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

/// Calories: the ring, "1,240 of 2,100 kcal", the favourite meals to log. In a ScrollView.
public struct CaloriesPageContent: View {
    @Environment(\.watchStrings) private var strings
    @Environment(\.watchMetricScale) private var metric
    let glance: WatchGlance
    let now: Date
    let send: (WatchAction.Kind) -> Void

    public init(glance: WatchGlance, now: Date, send: @escaping (WatchAction.Kind) -> Void) {
        self.glance = glance; self.now = now; self.send = send
    }

    public var body: some View {
        VStack(spacing: 8) {
            ring
                .padding(.vertical, 12)
            .accessibilityLabel(Text("\(glance.kcal) of \(glance.kcalGoal) kcal", bundle: strings))
            Text("\(glance.kcal) of \(glance.kcalGoal) kcal", bundle: strings)
                .font(.headline)
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            UpdatedLine(glance: glance, now: now)
            if let favorites = glance.favorites, !favorites.isEmpty {
                Text("Favourite meals", bundle: strings).font(.caption.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(favorites) { meal in
                    Button {
                        send(.logMeal(templateId: meal.id, kcal: meal.kcal))
                    } label: {
                        // Side by side where the name fits, else the calories under it.
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                Text(verbatim: meal.name).lineLimit(1)
                                Spacer(minLength: 4)
                                kcal(meal)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: meal.name).lineLimit(2).minimumScaleFactor(0.85)
                                kcal(meal)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .watchButton()
                    .accessibilityLabel(Text("Log \(meal.name)", bundle: strings))
                }
            }
        }
    }

    private func kcal(_ meal: WatchGlance.Favorite) -> some View {
        Text(verbatim: "+\(meal.kcal)").monospacedDigit().foregroundStyle(.orange).lineLimit(1).fixedSize()
    }

    @ViewBuilder private var ring: some View {
        #if os(macOS)
        // The Mac draws this gauge at a fixed 58 points: the tests use a ring of the
        // Watch's size (about 50 points, × 1.4).
        Circle().stroke(.orange, lineWidth: 6).frame(width: 70 * metric, height: 70 * metric)
        #else
        Gauge(value: glance.kcalProgress) {
            Image(systemName: "flame.fill")
        } currentValueLabel: {
            Text(glance.kcal.formatted()).monospacedDigit()
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(.orange)
        .scaleEffect(1.4)
        #endif
    }
}

public struct WaterPage: View {
    @Environment(\.watchStrings) private var strings
    let glance: WatchGlance
    let send: (WatchAction.Kind) -> Void

    public init(glance: WatchGlance, send: @escaping (WatchAction.Kind) -> Void) { self.glance = glance; self.send = send }

    public var body: some View {
        VStack(spacing: 10) {
            Label { Text("Water", bundle: strings) } icon: { Image(systemName: "drop.fill") }
                .font(.headline).foregroundStyle(.cyan)
            Text("\(glance.water ?? 0) of \(glance.waterGoal ?? 0) glasses", bundle: strings)
                .font(.title2.bold())
                .monospacedDigit()
                .multilineTextAlignment(.center)
            if let progress = glance.waterProgress { ProgressView(value: progress).tint(.cyan) }
            Button {
                send(.addWater)
            } label: {
                Label { Text("+1 glass of water", bundle: strings) } icon: { Image(systemName: "plus") }
            }
            .tint(.cyan)
            .watchButton()
        }
        .watchPage()
    }
}

public struct FastPage: View {
    @Environment(\.watchStrings) private var strings
    @Environment(\.locale) private var locale
    let glance: WatchGlance
    let send: (WatchAction.Kind) -> Void

    public init(glance: WatchGlance, send: @escaping (WatchAction.Kind) -> Void) { self.glance = glance; self.send = send }

    public var body: some View {
        VStack(spacing: 10) {
            Label { Text("Fasting", bundle: strings) } icon: { Image(systemName: "timer") }
                .font(.headline).foregroundStyle(.orange)
            if let start = glance.fastStartedAt {
                WatchTimer(range: start...Date.distantFuture, fonts: [.title2.bold(), .title3.bold(), .headline])
                if let end = glance.fastTargetEnd {
                    Text("Goal at \(end.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))",
                         bundle: strings)
                        .font(.footnote).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Button(role: .destructive) { send(.stopFast) } label: { Text("Stop fast", bundle: strings) }
                    .watchButton()
            } else {
                Text("Not fasting", bundle: strings).font(.title3).foregroundStyle(.secondary)
                if glance.fastNextTargetMinutes != nil {
                    Button { send(.startFast) } label: { Text("Start fast", bundle: strings) }.tint(.orange)
                        .watchButton()
                }
            }
        }
        .watchPage()
    }
}

public struct WorkoutPage: View {
    @Environment(\.watchStrings) private var strings
    @Environment(\.locale) private var locale
    let glance: WatchGlance

    public init(glance: WatchGlance) { self.glance = glance }

    public var body: some View {
        VStack(spacing: 8) {
            Label { Text("Next workout", bundle: strings) } icon: { Image(systemName: "dumbbell.fill") }
                .font(.headline).foregroundStyle(.green)
            Text(verbatim: glance.nextWorkoutTitle ?? "").font(.title3.bold()).multilineTextAlignment(.center)
            if let at = glance.nextWorkoutAt {
                Text(at.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
                    .font(.title2).monospacedDigit()
            }
        }
        .watchPage()
    }
}
