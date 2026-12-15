import WidgetKit
import SwiftUI
import WellnessServices

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: nil, actions: .none)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry.at(.now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        // Now, midnight (so "today" rolls to zero on time) and each event start (its
        // "Mark done" button moves on); asks again after the last (`WidgetTimelinePolicy`).
        let now = Date.now
        let dates = WidgetTimelinePolicy.entryDates(snapshot: WidgetSnapshotStore.load(), from: now, events: true)
        completion(Timeline(entries: dates.map(TodayEntry.at),
                            policy: .after(WidgetTimelinePolicy.refreshDate(entries: dates, now: now))))
    }
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    /// The buttons (§25 H6); `.none` while `ReleaseScope.showsHomeEditor` is off.
    let actions: WidgetQuickActions

    static func at(_ date: Date) -> TodayEntry {
        let snapshot = WidgetSnapshotStore.loadResolved(at: date)
        return TodayEntry(date: date, snapshot: snapshot,
                          actions: WidgetQuickActions.resolve(snapshot: snapshot, at: date))
    }
}

struct TodayWidget: Widget {
    let kind = "TodayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .widgetURL(WellnessDeepLink.meals.url)
                .widgetTypeCap()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Today's nutrition at a glance.")
        .supportedFamilies(galleryFamilies(kind))
    }
}

struct TodayWidgetView: View {
    let entry: TodayEntry
    /// Which numbers to show (§25 H5, Pro); `.all` = the widget as it has always been.
    var options: TodayWidgetOptions = .all
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snapshot = entry.snapshot {
            HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                // Meals hidden in the app (L14): no calorie or macro lines.
                if snapshot.shows(.meals) {
                if options.calories {
                HStack {
                    ProgressRing(progress: snapshot.kcalProgress, color: .green, size: 44)
                        .overlay {
                            Text(verbatim: "\(Int(snapshot.todayKcal))")
                                .font(.system(size: 10, weight: .bold))
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(Int(snapshot.todayKcal))/\(Int(snapshot.kcalGoal))")
                            .font(.caption.bold())
                        Text("kcal")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                }
                if options.macros {
                HStack(spacing: 8) {
                    MacroChip(label: "P", grams: Int(snapshot.todayProtein), color: .blue)
                    MacroChip(label: "C", grams: Int(snapshot.todayCarbs), color: .orange)
                    MacroChip(label: "F", grams: Int(snapshot.todayFat), color: .yellow)
                }
                }
                }
                if snapshot.showsWater && options.water {
                    HStack(spacing: 4) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.cyan)
                        Text("Water \(snapshot.waterGlasses ?? 0)/\(snapshot.waterGoal ?? 0)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        ProgressView(value: snapshot.waterProgress)
                            .tint(.cyan)
                        // Small: a compact "+" in the water line (§25 H6).
                        if entry.actions.addWater && family == .systemSmall {
                            Button(intent: AddWaterGlassIntent()) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 16))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.cyan)
                            .accessibilityLabel(Text("Add a glass of water"))
                        }
                    }
                }
            }
            buttons
            }
        } else {
            Text("Open the app to start tracking")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

extension TodayWidgetView {
    /// "+1 glass" and "Weigh in" (§25 H6), medium and up, in a column at the trailing
    /// edge (the left in Hebrew) so the numbers keep their height. A small widget has
    /// its "+" in the water line and no "Weigh in" (links need a medium widget).
    @ViewBuilder
    var buttons: some View {
        let roomy = family != .systemSmall
        let water = roomy && entry.actions.addWater && options.water && entry.snapshot?.showsWater == true
        let weigh = roomy && entry.actions.weighIn
        if water || weigh {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                if water { AddWaterButton() }
                if weigh { WeighInLink() }
            }
            .fixedSize()
        }
    }
}

struct ProgressRing: View {
    let progress: Double
    let color: Color
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.2), lineWidth: 4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

struct MacroChip: View {
    let label: String
    let grams: Int
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text("\(grams) g")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }
}
