import SwiftUI
import WidgetKit
import WellnessServices

// The Dynamic Island regions and the sleep Live Activity, from plain values. The
// ActivityKit side (`Widgets/*LiveActivity.swift`) places them in the island's regions
// and passes buttons in. The island is small and fixed: every text here shrinks, then
// falls back to something shorter, before it is cut.

// MARK: - Fasting

/// Expanded centre: "Fasting" / "Goal reached" over the time fasted.
public struct FastIslandCenter: View {
    let start: Date
    let reached: Bool

    public init(start: Date, reached: Bool) { self.start = start; self.reached = reached }

    public var body: some View {
        // Large text: a smaller timer before anything spills out of the island.
        ViewThatFits(in: .vertical) {
            stack([.title2, .title3, .headline, .subheadline])
            stack([.subheadline, .caption])
            timer([.headline, .subheadline, .caption])
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stack(_ fonts: [Font]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            FastTitle(reached: reached).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            timer(fonts)
        }
    }

    private func timer(_ fonts: [Font]) -> some View {
        FittingTimer(range: start...Date.distantFuture, countsDown: false, fonts: fonts.map { $0.bold().monospacedDigit() })
    }
}

/// Expanded trailing: "Goal" over its time.
public struct FastIslandTrailing: View {
    @Environment(\.extensionStrings) private var strings
    let targetEnd: Date

    public init(targetEnd: Date) { self.targetEnd = targetEnd }

    public var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("Goal", bundle: strings).font(.caption).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(targetEnd, style: .time).font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// A timer in a compact region: the first font that fits `maxWidth`, down to a fixed
/// 10 points (the island does not grow with Dynamic Type, and "15:00:00" must fit).
public struct IslandCompactTimer: View {
    @Environment(\.metricScale) private var metric
    let range: ClosedRange<Date>
    let countsDown: Bool
    let maxWidth: CGFloat

    public init(range: ClosedRange<Date>, countsDown: Bool, maxWidth: CGFloat) {
        self.range = range; self.countsDown = countsDown; self.maxWidth = maxWidth
    }

    public var body: some View {
        FittingTimer(range: range, countsDown: countsDown,
                     fonts: ([.body, .callout, .caption, .caption2, .system(size: 10 * metric, weight: .medium)] as [Font])
                         .map { $0.monospacedDigit() })
            .frame(maxWidth: maxWidth * metric)
    }
}

// MARK: - Workout

/// Expanded leading: the template's name.
public struct WorkoutIslandLeading: View {
    let templateName: String

    public init(templateName: String) { self.templateName = templateName }

    public var body: some View {
        WorkoutTitleLabel(templateName: templateName)
            .font(.caption)
            .lineLimit(1).minimumScaleFactor(0.85)
    }
}

/// Expanded trailing: "Set 2/4".
public struct WorkoutIslandTrailing: View {
    @Environment(\.extensionStrings) private var strings
    let values: WorkoutActivityValues

    public init(values: WorkoutActivityValues) { self.values = values }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            Text("Set \(values.currentSet)/\(values.totalSets)", bundle: strings).lineLimit(1)
            Text(verbatim: "\(values.currentSet)/\(values.totalSets)").lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.caption.bold().monospacedDigit())
    }
}

/// Expanded bottom: resting, the countdown and the exercise; otherwise the exercise and
/// the phase. The exercise is the one that gives way.
public struct WorkoutIslandBottom: View {
    let values: WorkoutActivityValues
    let phase: WorkoutActivityPhase

    public init(values: WorkoutActivityValues, phase: WorkoutActivityPhase) { self.values = values; self.phase = phase }

    public var body: some View {
        switch phase {
        case .resting(let range):
            HStack {
                Image(systemName: "timer")
                RestTimer(range: range, fonts: [.title2, .title3, .headline])
                    .layoutPriority(1)
                Spacer(minLength: 8)
                Text(verbatim: values.exerciseName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
        case let other:
            HStack {
                Text(verbatim: values.exerciseName)
                    .font(.headline)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                WorkoutPhaseBadge(phase: other)
                    .layoutPriority(1)
            }
        }
    }
}

/// Compact trailing: the rest countdown, or "2/4".
public struct WorkoutIslandCompactTrailing: View {
    let values: WorkoutActivityValues
    let phase: WorkoutActivityPhase

    public init(values: WorkoutActivityValues, phase: WorkoutActivityPhase) { self.values = values; self.phase = phase }

    public var body: some View {
        if case .resting(let range) = phase {
            IslandCompactTimer(range: range, countsDown: true, maxWidth: 44)
        } else {
            Text(verbatim: "\(values.currentSet)/\(values.totalSets)")
                .font(.caption.bold().monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Sleep

/// "Sleep" with the moon.
public struct SleepTitle: View {
    @Environment(\.extensionStrings) private var strings
    var tracking = false

    public init(tracking: Bool = false) { self.tracking = tracking }

    public var body: some View {
        Label { Text(tracking ? "Sleep Tracking" : "Sleep", bundle: strings) } icon: { Image(systemName: "moon.zzz.fill") }
            .foregroundStyle(.purple)
    }
}

/// The sleep Live Activity on the Lock Screen (`small == false`) or the Watch Smart Stack.
public struct SleepActivityLayout: View {
    @Environment(\.locale) private var locale
    @Environment(\.extensionStrings) private var strings
    let start: Date
    let small: Bool

    public init(start: Date, small: Bool) { self.start = start; self.small = small }

    private func wrist(since showsSince: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            SleepTitle().font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.7)
            FittingTimer(range: timer, countsDown: false,
                         fonts: ([.title2, .title3, .headline, .subheadline] as [Font]).map { $0.bold().monospacedDigit() })
            if showsSince {
                Text("Since \(since)", bundle: strings)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private var since: String { start.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)) }
    private var timer: ClosedRange<Date> { start...Date.distantFuture }

    public var body: some View {
        if small {
            // The wrist (Smart Stack, no Watch app — P2): how long asleep, and since when;
            // the "since" line goes first when large text leaves no room.
            ViewThatFits(in: .vertical) {
                wrist(since: true)
                wrist(since: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        } else {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    ViewThatFits(in: .horizontal) {
                        SleepTitle(tracking: true).lineLimit(1)
                        SleepTitle().lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.subheadline.bold())
                    Text("Since \(since)", bundle: strings)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 8)
                FittingTimer(range: timer, countsDown: false,
                             fonts: ([.title2, .title3, .headline] as [Font]).map { $0.bold().monospacedDigit() })
                    .layoutPriority(1)
            }
            .padding()
        }
    }
}

/// Expanded bottom: "Sleeping since 23:10".
public struct SleepIslandBottom: View {
    @Environment(\.locale) private var locale
    @Environment(\.extensionStrings) private var strings
    let start: Date

    public init(start: Date) { self.start = start }

    public var body: some View {
        let since = start.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
        HStack {
            ViewThatFits(in: .horizontal) {
                Text("Sleeping since \(since)", bundle: strings).lineLimit(1)
                Text("Since \(since)", bundle: strings).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }
}
