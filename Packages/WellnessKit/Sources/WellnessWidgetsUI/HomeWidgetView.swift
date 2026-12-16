import SwiftUI
import WellnessServices
import WidgetKit

// One Home widget (F6 §25), drawn like an iOS widget: a rounded 20pt container, the
// category's icon and accent, the value with its unit, the goal and progress, and a
// tiny trend. Four clean layouts from the same reading: ⅓ width, ½ width, full width,
// and big (full width, double height). Leading-aligned like iOS widgets, so in Hebrew
// everything reads from the right. Dynamic Type: text that can't fit falls back to a
// shorter form (`ViewThatFits`) rather than being cut.

/// Heights of a widget row. A big widget is two regular rows high, like an iOS
/// Large widget.
public enum HomeWidgetMetrics {
    /// How many widgets share a Home row at a text size: one at the accessibility
    /// sizes (the widget then grows to show everything), three otherwise.
    public static func maxPerRow(_ size: DynamicTypeSize) -> Int {
        size.isAccessibilitySize ? 1 : 3
    }

    public static let regularHeight: CGFloat = 112
    public static let bigHeight: CGFloat = 2 * regularHeight + 12
    public static let cornerRadius: CGFloat = 20
    public static let rowSpacing: CGFloat = 12

    public static func padding(_ width: HomeWidgetWidth) -> CGFloat { width == .third ? 11 : 14 }

    /// Edit mode's "−" badge: centered on the widget's corner, as on the iPhone, so it
    /// reaches only half its size into the widget — inside the padding of a widget (11+)
    /// and an original card (16), never over content at any text size.
    public static let removeBadgeSize: CGFloat = 22
    public static var removeBadgeReach: CGFloat { removeBadgeSize / 2 }

    /// Edit mode's jiggle: 0.7° each way, less for a tall widget (an original card at an
    /// accessibility text size) so its corners never swing more than `jiggleReach`
    /// toward a neighbour.
    public static let jiggleDegrees: Double = 0.7
    public static let jiggleReach: Double = 2.5
    public static func jiggleDegrees(height: CGFloat) -> Double {
        guard height > 0 else { return jiggleDegrees }
        let limit = asin(min(jiggleReach / (Double(height) / 2), 1)) * 180 / .pi
        return min(jiggleDegrees, limit)
    }
}

public struct HomeWidgetView<Accessory: View>: View {
    @Environment(\.homeWidgetTimerPause) private var timerPause
    @Environment(\.homeWidgetPalette) private var palette
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.homeWidgetIsWidgetKitHost) private var inWidgetKit
    @Environment(\.widgetRenderingMode) private var renderingMode

    let kind: HomeCardKind
    let reading: HomeWidgetReading
    let width: HomeWidgetWidth
    let big: Bool
    let accessory: Accessory
    let accessoryInCorner: Bool

    /// `accessory`: an action the host adds under the content (the app's "+1 glass",
    /// a widget's App Intent button). Kept out of the widget's VoiceOver summary so it
    /// stays its own button.
    /// `accessoryInCorner`: a small (icon) button goes in the widget's top trailing
    /// corner beside the title instead of under the content, so it never takes the
    /// value's room in a regular-height widget (big widgets keep it underneath).
    public init(
        kind: HomeCardKind, reading: HomeWidgetReading, width: HomeWidgetWidth, big: Bool = false,
        accessoryInCorner: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.accessoryInCorner = accessoryInCorner && !big
        self.kind = kind
        self.reading = reading
        self.width = big ? .full : width
        self.big = big
        self.accessory = accessory()
    }

    private var accent: Color { palette.accent(kind.category) }

    /// The height inside the padding.
    private var innerHeight: CGFloat {
        (big ? HomeWidgetMetrics.bigHeight : HomeWidgetMetrics.regularHeight) - 2 * HomeWidgetMetrics.padding(width)
    }

    /// Every widget is exactly its slot's height, so a row never grows and nothing is
    /// clipped: each layout offers a rich, a compact and a minimal form and the first
    /// that fits is drawn (iOS text is larger than the Mac's, and Dynamic Type larger
    /// still). At accessibility text sizes (one widget per row) the widget grows
    /// instead and shows everything.
    public var body: some View {
        let grows = typeSize.isAccessibilitySize && !inWidgetKit
        let stack = VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                HomeWidgetHeader(kind: kind, accent: accent, compact: width == .third)
                    .padding(.trailing, accessoryInCorner ? 34 : 0)
                content
                    .frame(maxWidth: .infinity, maxHeight: grows ? nil : .infinity, alignment: .bottomLeading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilitySummary))
            if !accessoryInCorner { accessory }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if accessoryInCorner { accessory }
        }
        if inWidgetKit {
            // The system sizes the widget; no slot height, no padding of our own.
            stack.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            stack
                .frame(minHeight: innerHeight, maxHeight: grows ? nil : innerHeight, alignment: .topLeading)
                .homeWidgetContainer(width: width)
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let empty = reading.empty {
            emptyBody(empty)
        } else {
            switch kind {
            case .nextWorkout: eventBody
            case .insights: insightBody
            case .quickLog: EmptyView()
            default: valueBody
            }
        }
    }

    @ViewBuilder
    private var valueBody: some View {
        if big {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 8) {
                    valueLine(font: .system(.largeTitle, design: .rounded).bold())
                        .widgetAccentable()
                    goalRow
                    captionLine
                    if reading.hasTrend {
                        HomeWidgetSparkline(values: reading.trend, color: accent)
                            .frame(minHeight: 40, maxHeight: 96)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    valueLine(font: .system(.title, design: .rounded).bold())
                    goalRow
                    captionLine
                }
                compactValue(.title2)
            }
        } else if width == .full {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 4) {
                    valueWithTrend(.title2)
                    captionLine
                    goalRow
                }
                VStack(alignment: .leading, spacing: 4) {
                    valueWithTrend(.title3)
                    if reading.progress != nil { goalRow } else { captionLine }
                }
                compactValue(.title3)
            }
        } else if width == .half {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 4) {
                    valueLine(font: .system(.title2, design: .rounded).bold())
                    if reading.progress != nil {
                        goalRow
                        leftLine
                    } else if reading.hasTrend {
                        HomeWidgetSparkline(values: reading.trend, color: accent).frame(height: 16)
                        captionLine
                    } else {
                        captionLine
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    valueLine(font: .system(.title3, design: .rounded).bold())
                    if reading.progress != nil { goalRow } else { captionLine }
                }
                compactValue(.title3)
            }
        } else {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 4) {
                    valueLine(font: .system(.title3, design: .rounded).bold())
                    if reading.progress != nil {
                        goalRow
                        leftLine
                    } else {
                        captionLine
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    valueLine(font: .system(.title3, design: .rounded).bold())
                    if reading.progress != nil { goalRow } else { captionLine }
                }
                VStack(alignment: .leading, spacing: 3) {
                    compactValue(.headline)
                    if reading.progress != nil { progressBar }
                }
                compactValue(.headline)
            }
        }
    }

    /// The value with its trend line at the trailing end (full width).
    private func valueWithTrend(_ style: Font.TextStyle) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            valueLine(font: .system(style, design: .rounded).bold())
            Spacer(minLength: 0)
            if reading.hasTrend {
                HomeWidgetSparkline(values: reading.trend, color: accent)
                    .frame(maxWidth: 120, maxHeight: 30)
            }
        }
    }

    /// The last resort: the value alone, scaled down rather than cut.
    private func compactValue(_ style: Font.TextStyle) -> some View {
        valueLine(font: .system(style, design: .rounded).bold())
            .minimumScaleFactor(0.6)
    }

    /// Nothing to show yet: a muted dash where the number goes (so a first-day Home
    /// still reads as a row of widgets), then why. Smaller type and a third line before
    /// the dash goes, and shrinking before any "…".
    @ViewBuilder
    private func emptyBody(_ empty: HomeWidgetEmpty) -> some View {
        let text = HomeWidgetCopy.emptyMessage(empty, kind: kind)
        let base: Font = width == .third ? .caption2 : (big ? .subheadline : .caption)
        let lines = big ? 4 : 3
        let dash = Text(verbatim: "—")
            .font(.system(width == .third ? .title3 : .title2, design: .rounded).bold())
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
        ViewThatFits(in: .vertical) {
            if Self.showsDash(kind) {
                VStack(alignment: .leading, spacing: 2) {
                    dash
                    emptyText(text, base)
                }
            }
            emptyText(text, base)
            emptyText(text, .caption2)
            Text(text).font(.caption2).homeWidgetSecondaryText().lineLimit(lines).minimumScaleFactor(0.6)
        }
    }

    /// Whole, at its natural height: `ViewThatFits` takes it only if every line fits
    /// (a line limit would report a cut text as fitting).
    private func emptyText(_ text: String, _ font: Font) -> some View {
        Text(text).font(font).homeWidgetSecondaryText()
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Widgets whose body is a number get the dash; text widgets only the message.
    static func showsDash(_ kind: HomeCardKind) -> Bool {
        switch kind {
        case .nextWorkout, .insights, .quickLog, .todaySchedule: false
        default: true
        }
    }

    /// The value and its unit on one line, or the unit under it when that doesn't fit,
    /// or both scaled down a little — the unit never drops, a long Hebrew unit
    /// ("קק״ל", "צעדים") at ⅓ width goes under the number.
    private func valueLine(font: Font) -> some View {
        let unit = unitText
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                valueText.font(font).widgetAccentable()
                if let unit { Text(unit).font(.caption).homeWidgetSecondaryText() }
                if kind == .lastNightSleep, !big, width != .third { sleepTimes.font(.caption) }
            }
            VStack(alignment: .leading, spacing: 0) {
                valueText.font(font).widgetAccentable()
                if let unit { Text(unit).font(.caption2).homeWidgetSecondaryText() }
            }
            VStack(alignment: .leading, spacing: 0) {
                valueText.font(font).widgetAccentable().minimumScaleFactor(0.55)
                if let unit { Text(unit).font(.caption2).homeWidgetSecondaryText().minimumScaleFactor(0.7) }
            }
        }
        .lineLimit(1)
    }

    /// A running fast counts live inside a widget (the app redraws every minute).
    private var valueText: Text {
        if inWidgetKit, kind == .fasting, reading.empty == nil, let start = reading.date {
            return homeWidgetElapsed(since: start, pause: timerPause).monospacedDigit()
        }
        return Text(formatted(reading.value ?? 0)).monospacedDigit()
    }

    /// Tinted / accented Home Screens draw every accentable part in one colour, so the
    /// accent's own pale shades would vanish into it.
    private var isFullColor: Bool { renderingMode == .fullColor }

    private var unitText: String? {
        HomeWidgetCopy.unit(reading.unit, value: reading.value)
    }

    /// The progress bar with "of 2,000" beside it, on one line (under it when the
    /// widget is too narrow).
    @ViewBuilder
    private var goalRow: some View {
        if let goal = reading.goal, reading.progress != nil {
            let ofGoal = Text(String(localized: "widgetOfGoal \(formatted(goal))", bundle: .module))
                .font(width == .full && !big ? .caption : .caption2)
                .homeWidgetSecondaryText()
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    progressBar.frame(minWidth: 40)
                    ofGoal
                }
                VStack(alignment: .leading, spacing: 3) {
                    ofGoal
                    progressBar
                }
            }
        } else if kind == .lastNightSleep, big {
            sleepTimes.font(.subheadline).homeWidgetSecondaryText()
        }
    }

    /// "48 g left" under the goal, or "Goal reached" (not when the value already is
    /// what's left).
    @ViewBuilder
    private var leftLine: some View {
        if let value = reading.value, let goal = reading.goal, reading.progress != nil,
           reading.caption != .remainingToday, reading.caption != .remainingThisWeek {
            Group {
                if value >= goal {
                    Text("widgetGoalReached", bundle: .module)
                } else {
                    let left = goal - value
                    let unit = HomeWidgetCopy.unit(reading.unit, value: left)
                    Text(String(localized: "widgetLeft \(formatted(left) + (unit.map { " " + $0 } ?? ""))", bundle: .module))
                }
            }
            .font(width == .third ? .caption2 : .caption)
            .homeWidgetSecondaryText()
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private var progressBar: some View {
        if inWidgetKit, kind == .fasting, reading.empty == nil, let start = reading.date, let goal = reading.goal {
            ProgressView(timerInterval: start...start.addingTimeInterval(goal * 60), countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(accent)
            .widgetAccentable()
        } else {
            staticProgressBar
        }
    }

    private var staticProgressBar: some View {
        Capsule()
            .fill(isFullColor ? AnyShapeStyle(accent.opacity(0.2)) : AnyShapeStyle(.primary.opacity(0.15)))
            .frame(minWidth: 0, maxWidth: .infinity)
            .frame(height: big ? 8 : 5)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(accent).frame(width: geo.size.width * (reading.progress ?? 0))
                        .widgetAccentable()
                }
            }
            .accessibilityHidden(true)
    }

    /// The change and what the value means: on one line, or the meaning under the
    /// change in a narrow widget, never cut mid-word.
    @ViewBuilder
    private var captionLine: some View {
        let font: Font = width == .third ? .caption2 : .caption
        if let change = reading.change {
            let changeText = Text(signed(change) + (unitText.map { " " + $0 } ?? ""))
                .font(font.weight(.semibold).monospacedDigit())
                // Primary, not the accent: yellow (fat, insights) is unreadable as text
                // on a light widget.
                .foregroundStyle(.primary)
            let meaning = reading.caption.map {
                Text(HomeWidgetCopy.caption($0)).font(font).homeWidgetSecondaryText()
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { changeText; meaning }
                VStack(alignment: .leading, spacing: 0) { changeText; meaning }
                changeText.minimumScaleFactor(0.7)
            }
            .lineLimit(1)
        } else if let caption = reading.caption {
            Text(HomeWidgetCopy.caption(caption))
                .font(font)
                .homeWidgetSecondaryText()
                .lineLimit(width == .third ? 2 : 1)
                .minimumScaleFactor(0.8)
        }
    }

    private var sleepTimes: some View {
        HStack(spacing: 3) {
            if let start = reading.date, let end = reading.endDate {
                Text(start, format: .dateTime.hour().minute())
                Text(verbatim: "–")
                Text(end, format: .dateTime.hour().minute())
            }
        }
        .homeWidgetSecondaryText()
        .monospacedDigit()
    }

    /// The next workout and when. Its whole name in smaller type and more lines before
    /// its short name ("רגליים, ישבן וגב תחתון — אימון כוח מלא" → "רגליים"), shrinking
    /// before any "…". The time always shows.
    private var eventBody: some View {
        let title = reading.text ?? ""
        let short = HomeWidgetCopy.shortTitle(title)
        let titleFont: Font = width == .third ? .subheadline.bold() : .headline
        let lines = big ? 3 : 2
        return VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .vertical) {
                eventTitle(title, titleFont)
                eventTitle(title, .subheadline.bold())
                eventTitle(short, titleFont)
                Text(short).font(.subheadline.bold()).lineLimit(lines).minimumScaleFactor(0.6)
            }
            if let date = reading.date {
                Text(date, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.caption)
                    .homeWidgetSecondaryText()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
    }

    /// Whole, at its natural height (see `emptyText`).
    private func eventTitle(_ text: String, _ font: Font) -> some View {
        Text(text).font(font).fixedSize(horizontal: false, vertical: true)
    }

    /// The insight, whole and as large as fits: smaller type before fewer words. Only
    /// when even the smallest can't hold it does it end in "…" (the whole sentence is
    /// a tap away). Never scaled: scaled multi-line text can spill past the edge.
    private var insightBody: some View {
        let text = reading.text ?? ""
        let lines = big ? 8 : (width == .third ? 4 : 3)
        return ViewThatFits(in: .vertical) {
            if width != .third {
                Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            Text(text).font(.caption).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.caption2).fixedSize(horizontal: false, vertical: true)
            Text(text).font(.caption2).lineLimit(lines)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Formatting

    private func formatted(_ value: Double) -> String {
        if reading.unit == .duration {
            let minutes = Int(value.rounded())
            return String(format: "%d:%02d", minutes / 60, minutes % 60)
        }
        return value.formatted(.number.precision(.fractionLength(reading.unit.decimals)).locale(locale))
    }

    private func signed(_ value: Double) -> String {
        (value > 0 ? "+" : "") + formatted(value)
    }

    private var accessibilitySummary: String {
        HomeWidgetSpeech(locale: locale, timeZone: timeZone).summary(kind, reading)
    }
}

public extension HomeWidgetView where Accessory == EmptyView {
    init(kind: HomeCardKind, reading: HomeWidgetReading, width: HomeWidgetWidth, big: Bool = false) {
        self.init(kind: kind, reading: reading, width: width, big: big, accessoryInCorner: false) { EmptyView() }
    }
}

/// The icon in its tinted circle and the title. A narrow widget that can't fit the
/// title at a large text size shows a smaller title, then the icon alone (VoiceOver
/// still reads the title).
struct HomeWidgetHeader: View {
    let kind: HomeCardKind
    let accent: Color
    var compact = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                icon
                Text(HomeWidgetCopy.title(kind)).font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            }
            HStack(spacing: 4) {
                icon
                Text(HomeWidgetCopy.title(kind)).font(.caption2.weight(.semibold))
            }
            icon
        }
        .lineLimit(1)
        .foregroundStyle(.primary)
    }

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var icon: some View {
        Image(systemName: HomeWidgetCopy.icon(kind))
            .font(.caption.weight(.bold))
            .foregroundStyle(accent)
            .widgetAccentable()
            .frame(width: 22, height: 22)
            .background(renderingMode == .fullColor ? accent.opacity(0.15) : Color.primary.opacity(0.12), in: Circle())
    }
}

/// A tiny trend line with a soft fill, oldest on the left.
public struct HomeWidgetSparkline: View {
    let values: [Double]
    let color: Color

    public init(values: [Double], color: Color) {
        self.values = values
        self.color = color
    }

    public var body: some View {
        GeometryReader { geo in
            let points = Self.points(values, in: geo.size)
            ZStack {
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: CGPoint(x: first.x, y: geo.size.height))
                    points.forEach { path.addLine(to: $0) }
                    path.addLine(to: CGPoint(x: points.last?.x ?? 0, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [color.opacity(0.25), color.opacity(0.02)],
                                     startPoint: .top, endPoint: .bottom))
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    points.dropFirst().forEach { path.addLine(to: $0) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        // Time runs left to right in both languages, like the app's charts.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count >= 2, let low = values.min(), let high = values.max() else { return [] }
        let span = high - low
        let inset: CGFloat = 2
        return values.enumerated().map { i, v in
            let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
            let y = span == 0 ? size.height / 2
                : inset + (size.height - 2 * inset) * (1 - CGFloat((v - low) / span))
            return CGPoint(x: x, y: y)
        }
    }
}

public extension View {
    /// The container every Home widget shares: padded, on a 20pt rounded surface.
    func homeWidgetContainer(width: HomeWidgetWidth = .full) -> some View {
        modifier(HomeWidgetContainer(width: width))
    }
}

struct HomeWidgetContainer: ViewModifier {
    @Environment(\.homeWidgetPalette) private var palette
    let width: HomeWidgetWidth

    func body(content: Content) -> some View {
        content
            .themeSurfaceText(palette.surfaceHex)
            .padding(HomeWidgetMetrics.padding(width))
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(palette.background,
                        in: RoundedRectangle(cornerRadius: HomeWidgetMetrics.cornerRadius, style: .continuous))
    }
}

/// What VoiceOver reads for a Home widget (§25): the title, then value, goal and unit as
/// one phrase — the iOS widgets' own (`HomeCardKind.spokenValue`), "1,200 מתוך 2,670
/// קלוריות" — the change and its meaning, or the reason there is nothing to show.
public struct HomeWidgetSpeech: Sendable {
    public let locale: Locale
    public let timeZone: TimeZone

    public init(locale: Locale, timeZone: TimeZone) {
        self.locale = locale
        self.timeZone = timeZone
    }

    public func summary(_ kind: HomeCardKind, _ reading: HomeWidgetReading) -> String {
        var parts = [HomeWidgetCopy.title(kind)]
        if let empty = reading.empty {
            parts.append(HomeWidgetCopy.emptyMessage(empty, kind: kind))
            return parts.joined(separator: ", ")
        }
        if let phrase = kind.spokenValue(reading, locale: locale, timeZone: timeZone) {
            parts.append(phrase)
        } else {
            if let text = reading.text { parts.append(text) }
            if let date = reading.date, kind == .nextWorkout {
                parts.append(date.formatted(.dateTime.weekday(.wide).hour().minute().locale(locale)))
            }
            if let value = reading.value {
                parts.append([formatted(value, reading.unit), HomeWidgetCopy.unit(reading.unit, value: value)]
                    .compactMap { $0 }.joined(separator: " "))
            }
            if let goal = reading.goal, reading.progress != nil {
                parts.append(String(localized: "widgetOfGoal \(formatted(goal, reading.unit))", bundle: .module))
            }
        }
        if let change = reading.change { parts.append((change > 0 ? "+" : "") + formatted(change, reading.unit)) }
        if let caption = reading.caption, kind != .nextWorkout { parts.append(HomeWidgetCopy.caption(caption)) }
        return parts.joined(separator: ", ")
    }

    /// Calories and each macro, each as the shared phrase.
    public func nutritionSummary(_ reading: HomeNutritionReading) -> String {
        var parts = [HomeWidgetCopy.title(.nutrition)]
        if let empty = reading.empty { return (parts + [HomeWidgetCopy.emptyMessage(empty, kind: .calories)]).joined(separator: ", ") }
        for (kind, r) in [(HomeCardKind.calories, reading.calories)] + reading.macros {
            if let phrase = kind.spokenValue(r, locale: locale, timeZone: timeZone) {
                parts.append(phrase)
            } else {
                parts.append(HomeWidgetCopy.title(kind) + " " + formatted(r.value ?? 0, r.unit)
                             + (HomeWidgetCopy.unit(r.unit, value: r.value).map { " " + $0 } ?? ""))
            }
        }
        return parts.joined(separator: ", ")
    }

    private func formatted(_ value: Double, _ unit: HomeWidgetUnit) -> String {
        if unit == .duration {
            let minutes = Int(value.rounded())
            return String(format: "%d:%02d", minutes / 60, minutes % 60)
        }
        return value.formatted(.number.precision(.fractionLength(unit.decimals)).locale(locale))
    }
}
