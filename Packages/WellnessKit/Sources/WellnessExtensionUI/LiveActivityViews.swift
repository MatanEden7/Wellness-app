import SwiftUI
import WidgetKit
import WellnessServices

// The Live Activities' layouts (fasting and workout / rest timer), from plain values:
// the ActivityKit side (`Widgets/*LiveActivity.swift`) maps its content state onto these
// and passes the "Stop fast" button in.

// MARK: - Fasting

public enum FastStyle {
    public static let accent = Color.orange
}

/// The ring to the goal, filled by the system as time passes (full past the goal).
public struct FastRing: View {
    @Environment(\.metricScale) private var metric
    let range: ClosedRange<Date>
    let size: CGFloat
    var icon: Bool

    public init(range: ClosedRange<Date>, size: CGFloat, icon: Bool = true) {
        self.range = range; self.size = size; self.icon = icon
    }

    public var body: some View {
        #if os(macOS)
        // The tests' Mac drawing has no timer ring (it draws a placeholder larger than its
        // frame): a plain ring of the same size stands in. The extension is iOS only.
        Circle().stroke(FastStyle.accent, lineWidth: 4 * metric)
            .frame(width: size * metric, height: size * metric)
        #else
        ProgressView(timerInterval: range, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            if icon { Image(systemName: "timer").font(.system(size: size * metric * 0.4, weight: .bold)) }
        }
        .progressViewStyle(.circular)
        .tint(FastStyle.accent)
        .frame(width: size * metric, height: size * metric)
        #endif
    }
}

/// "Fasting", or "Goal reached" with a tick once the goal is passed.
public struct FastTitle: View {
    @Environment(\.extensionStrings) private var strings
    let reached: Bool

    public init(reached: Bool) { self.reached = reached }

    public var body: some View {
        if reached {
            // The tick goes before the words are cut.
            ViewThatFits(in: .horizontal) {
                Label { Text("Goal reached", bundle: strings) } icon: { Image(systemName: "checkmark.circle.fill") }
                Text("Goal reached", bundle: strings)
                Text("Goal reached", bundle: strings).minimumScaleFactor(0.7)
            }
        } else {
            Text("Fasting", bundle: strings)
        }
    }
}

/// The running fast on the Lock Screen (`small == false`) or the Watch Smart Stack.
/// Leading alignment throughout, so it mirrors in Hebrew.
public struct FastingActivityLayout<Stop: View>: View {
    @Environment(\.locale) private var locale
    @Environment(\.extensionStrings) private var strings
    let start: Date
    let targetMinutes: Int
    let targetEnd: Date
    let isStale: Bool
    let small: Bool
    let stop: Stop

    public init(start: Date, targetMinutes: Int, targetEnd: Date, isStale: Bool, small: Bool,
                @ViewBuilder stop: () -> Stop) {
        self.start = start; self.targetMinutes = targetMinutes; self.targetEnd = targetEnd
        self.isStale = isStale; self.small = small; self.stop = stop()
    }

    private var ring: ClosedRange<Date> { FastActivityPhase.ring(start: start, targetEnd: targetEnd) }
    private var reached: Bool {
        FastActivityPhase.phase(targetEnd: targetEnd, isStale: isStale, now: .now) == .goalReached
    }
    private var goalTime: String { targetEnd.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)) }

    /// "צום מ־08:00, היעד ב־00:00": times, so the label never goes stale.
    private var spoken: Text { Text(WidgetSpeech.fasting(since: start, goalAt: targetEnd, locale: locale)) }

    public var body: some View {
        if small {
            HStack(spacing: 8) {
                FastRing(range: ring, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    FastTitle(reached: reached).font(.caption2.bold()).foregroundStyle(FastStyle.accent)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    FittingTimer(range: start...Date.distantFuture, countsDown: false,
                                 fonts: ([.title3, .headline, .subheadline, .caption] as [Font]).map { $0.bold().monospacedDigit() })
                    Text("Goal \(goalTime)", bundle: strings)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        } else {
            HStack(spacing: 14) {
                FastRing(range: ring, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    FastTitle(reached: reached).font(.subheadline.bold()).foregroundStyle(FastStyle.accent)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    FittingTimer(range: start...Date.distantFuture, countsDown: false,
                                 fonts: ([.title, .title2, .title3, .headline] as [Font]).map { $0.bold().monospacedDigit() })
                    // "20 h goal · ends 04:00", or just "Goal 04:00" in a narrow column.
                    ViewThatFits(in: .horizontal) {
                        Text("\(targetMinutes / 60) h goal · ends \(goalTime)", bundle: strings).lineLimit(1)
                        Text("Goal \(goalTime)", bundle: strings).lineLimit(1)
                        Text("Goal \(goalTime)", bundle: strings).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                stop
            }
            .padding()
        }
    }
}

// MARK: - Workout / rest timer

/// What the workout activity shows, from its content state and attributes.
public struct WorkoutActivityValues: Sendable, Equatable {
    public var templateName: String
    public var startedAt: Date
    public var exerciseName: String
    public var currentSet: Int
    public var totalSets: Int
    public var restEndDate: Date?

    public init(templateName: String, startedAt: Date, exerciseName: String, currentSet: Int, totalSets: Int,
                restEndDate: Date?) {
        self.templateName = templateName; self.startedAt = startedAt; self.exerciseName = exerciseName
        self.currentSet = currentSet; self.totalSets = totalSets; self.restEndDate = restEndDate
    }
}

/// The wrist (Apple Watch Smart Stack, no Watch app — P2): one glance answers
/// "how long do I rest" or "what am I on". Leading alignment, so it reads right to left.
public struct WorkoutWatchView: View {
    @Environment(\.extensionStrings) private var strings
    let values: WorkoutActivityValues
    let phase: WorkoutActivityPhase

    public init(values: WorkoutActivityValues, phase: WorkoutActivityPhase) { self.values = values; self.phase = phase }

    public var body: some View {
        // Resting with large text: the countdown stays, the exercise under it goes.
        ViewThatFits(in: .vertical) {
            content(exercise: true)
            content(exercise: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
    }

    private func content(exercise showsExercise: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            // The phase in words where it fits, else its icon alone ("Rest over" is long).
            ViewThatFits(in: .horizontal) {
                header(WorkoutPhaseBadge(phase: phase, compact: true))
                header(WorkoutPhaseBadge(phase: phase, compact: true, iconOnly: true))
            }
            if case .resting(let range) = phase {
                RestTimer(range: range, fonts: [.title2, .title3, .headline, .subheadline])
                    .foregroundStyle(.orange)
                if showsExercise {
                    Text(verbatim: values.exerciseName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
            } else {
                Text(verbatim: values.exerciseName)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    private func header(_ badge: WorkoutPhaseBadge) -> some View {
        HStack(spacing: 4) {
            badge
            Spacer(minLength: 4)
            Text("Set \(values.currentSet)/\(values.totalSets)", bundle: strings)
                .font(.caption2.bold().monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
    }
}

/// The template name, or a localized "Workout" for a session with no template.
public struct WorkoutTitleLabel: View {
    @Environment(\.extensionStrings) private var strings
    let templateName: String

    public init(templateName: String) { self.templateName = templateName }

    public var body: some View {
        Label {
            if templateName.isEmpty {
                Text("Workout", bundle: strings)
            } else {
                Text(verbatim: templateName)
            }
        } icon: {
            Image(systemName: "dumbbell")
        }
    }
}

/// The Lock Screen form.
public struct WorkoutLiveActivityView: View {
    @Environment(\.extensionStrings) private var strings
    @Environment(\.locale) private var locale
    let values: WorkoutActivityValues
    let phase: WorkoutActivityPhase

    public init(values: WorkoutActivityValues, phase: WorkoutActivityPhase) { self.values = values; self.phase = phase }

    public var body: some View {
        VStack(spacing: 8) {
            HStack {
                WorkoutTitleLabel(templateName: values.templateName)
                    .font(.subheadline.bold())
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                Text("Set \(values.currentSet)/\(values.totalSets)", bundle: strings)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }

            HStack {
                Text(verbatim: values.exerciseName)
                    .font(.headline)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer()
                if case .resting(let range) = phase {
                    Label {
                        RestTimer(range: range, fonts: [.title3, .headline, .subheadline])
                    } icon: {
                        Image(systemName: "timer")
                    }
                    .foregroundStyle(.orange)
                    .layoutPriority(1)
                } else {
                    WorkoutPhaseBadge(phase: phase)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(phase == .working ? Color.green.opacity(0.2) : Color.secondary.opacity(0.15))
                        .clipShape(Capsule())
                        .layoutPriority(1)
                }
            }

            HStack {
                Text("Started \(values.startedAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))",
                     bundle: strings)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
            }
        }
    }
}

/// A running rest's countdown. The range comes from `WorkoutActivityPhase` (never
/// inverted: `Text(timerInterval:)` traps on that). Digits stay left to right in Hebrew:
/// a run of digits and ':' is one LTR run under the bidi rules.
/// Bold, in the first of `fonts` that fits (`FittingTimer`).
public struct RestTimer: View {
    let range: ClosedRange<Date>
    let fonts: [Font]

    public init(range: ClosedRange<Date>, fonts: [Font]) { self.range = range; self.fonts = fonts }

    public var body: some View {
        FittingTimer(range: range, countsDown: true, fonts: fonts.map { $0.bold().monospacedDigit() })
    }
}

/// "Working", "Rest", "Rest over" or "Not up to date", with its colour.
public struct WorkoutPhaseBadge: View {
    @Environment(\.extensionStrings) private var strings
    let phase: WorkoutActivityPhase
    var compact: Bool
    var iconOnly: Bool

    public init(phase: WorkoutActivityPhase, compact: Bool = false, iconOnly: Bool = false) {
        self.phase = phase; self.compact = compact; self.iconOnly = iconOnly
    }

    public var body: some View {
        if iconOnly {
            Image(systemName: icon).foregroundStyle(iconColor)
                .font(.caption2.bold())
                .accessibilityLabel(Text(title, bundle: strings))
        } else {
            label
        }
    }

    private var label: some View {
        HStack(spacing: 4) {
            if compact { Image(systemName: icon).foregroundStyle(iconColor) }
            Text(title, bundle: strings)
                .font(compact ? .caption2.bold() : .caption.bold())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var title: LocalizedStringKey {
        switch phase {
        case .resting: "Rest"
        case .restOver: "Rest over"
        case .working: "Working"
        // Short: it shares the row with the exercise's name.
        case .idle: "Not up to date"
        }
    }
    private var color: Color {
        switch phase {
        case .resting, .restOver: .orange
        case .working: .green
        case .idle: .secondary
        }
    }
    private var icon: String {
        switch phase {
        case .resting, .restOver: "timer"
        case .working: "dumbbell.fill"
        case .idle: "arrow.clockwise"
        }
    }
    private var iconColor: Color { phase == .working ? .blue : color }
}
