import SwiftUI
import WellnessServices

// One Home widget (F6 §25), drawn like an iOS widget: a rounded 20pt container, the
// category's icon and accent, the value with its unit, the goal and progress, and a
// tiny trend. Four clean layouts from the same reading: ⅓ width, ½ width, full width,
// and big (full width, double height). Leading-aligned like iOS widgets, so in Hebrew
// everything reads from the right. Dynamic Type: text that can't fit falls back to a
// shorter form (`ViewThatFits`) rather than being cut.

/// Heights of a widget row. A big widget is two regular rows high, like an iOS
/// Large widget.
public enum HomeWidgetMetrics {
    public static let regularHeight: CGFloat = 112
    public static let bigHeight: CGFloat = 2 * regularHeight + 12
    public static let cornerRadius: CGFloat = 20
    public static let rowSpacing: CGFloat = 12

    public static func padding(_ width: HomeWidgetWidth) -> CGFloat { width == .third ? 11 : 14 }
}

public struct HomeWidgetView<Accessory: View>: View {
    @Environment(\.homeWidgetPalette) private var palette
    @Environment(\.locale) private var locale

    let kind: HomeCardKind
    let reading: HomeWidgetReading
    let width: HomeWidgetWidth
    let big: Bool
    let accessory: Accessory

    /// `accessory`: an action the host adds under the content (the app's "+1 glass",
    /// a widget's App Intent button). Kept out of the widget's VoiceOver summary so it
    /// stays its own button.
    public init(
        kind: HomeCardKind, reading: HomeWidgetReading, width: HomeWidgetWidth, big: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.kind = kind
        self.reading = reading
        self.width = big ? .full : width
        self.big = big
        self.accessory = accessory()
    }

    private var accent: Color { palette.accent(kind.category) }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                HomeWidgetHeader(kind: kind, accent: accent, compact: width == .third)
                Spacer(minLength: 0)
                content
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilitySummary))
            accessory
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(minHeight: (big ? HomeWidgetMetrics.bigHeight : HomeWidgetMetrics.regularHeight)
               - 2 * HomeWidgetMetrics.padding(width))
        .homeWidgetContainer(width: width)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let empty = reading.empty {
            Text(HomeWidgetCopy.emptyMessage(empty))
                .font(width == .third ? .caption : .subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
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
            VStack(alignment: .leading, spacing: 8) {
                valueLine(font: .system(.largeTitle, design: .rounded).bold())
                goalBlock
                captionLine
                if reading.hasTrend {
                    Spacer(minLength: 4)
                    HomeWidgetSparkline(values: reading.trend, color: accent).frame(height: 72)
                }
            }
        } else if width == .full {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        valueLine(font: .system(.title, design: .rounded).bold())
                        captionLine
                    }
                    Spacer(minLength: 0)
                    if reading.hasTrend {
                        HomeWidgetSparkline(values: reading.trend, color: accent)
                            .frame(maxWidth: 120, maxHeight: 36)
                    }
                }
                goalBlock
            }
        } else if width == .half {
            VStack(alignment: .leading, spacing: 4) {
                valueLine(font: .system(.title2, design: .rounded).bold())
                if reading.progress != nil {
                    goalBlock
                } else if reading.hasTrend {
                    HomeWidgetSparkline(values: reading.trend, color: accent).frame(height: 18)
                    captionLine
                } else {
                    captionLine
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                valueLine(font: .system(.title3, design: .rounded).bold())
                if reading.progress != nil { progressBar } else { captionLine }
            }
        }
    }

    /// The value and its unit on one line, or the unit under it when that doesn't fit.
    private func valueLine(font: Font) -> some View {
        let unit = unitText
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                valueText.font(font)
                if let unit { Text(unit).font(.caption).foregroundStyle(.secondary) }
                if kind == .lastNightSleep, !big, width != .third { sleepTimes.font(.caption) }
            }
            VStack(alignment: .leading, spacing: 0) {
                valueText.font(font)
                if let unit { Text(unit).font(.caption2).foregroundStyle(.secondary) }
            }
            valueText.font(font).minimumScaleFactor(0.6)
        }
        .lineLimit(1)
    }

    private var valueText: Text {
        Text(formatted(reading.value ?? 0)).monospacedDigit()
    }

    private var unitText: String? {
        HomeWidgetCopy.unit(reading.unit, value: reading.value)
    }

    /// "of 2,000" and the progress bar.
    @ViewBuilder
    private var goalBlock: some View {
        if let goal = reading.goal, reading.progress != nil {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "widgetOfGoal \(formatted(goal))", bundle: .module))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                progressBar
            }
        } else if kind == .lastNightSleep, big {
            sleepTimes.font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var progressBar: some View {
        Capsule()
            .fill(accent.opacity(0.2))
            .frame(height: big ? 8 : 5)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(accent).frame(width: geo.size.width * (reading.progress ?? 0))
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var captionLine: some View {
        if let change = reading.change {
            HStack(spacing: 4) {
                Text(signed(change) + (unitText.map { " " + $0 } ?? ""))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent)
                if let caption = reading.caption {
                    Text(HomeWidgetCopy.caption(caption)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        } else if let caption = reading.caption {
            Text(HomeWidgetCopy.caption(caption))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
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
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }

    private var eventBody: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(reading.text ?? "")
                .font(width == .third ? .subheadline.bold() : .headline)
                .lineLimit(big ? 3 : 2)
                .minimumScaleFactor(0.8)
            if let date = reading.date {
                Text(date, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var insightBody: some View {
        Text(reading.text ?? "")
            .font(width == .third ? .caption : .subheadline)
            .lineLimit(big ? 8 : (width == .third ? 4 : 3))
            .minimumScaleFactor(0.75)
            .fixedSize(horizontal: false, vertical: true)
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

    /// What VoiceOver reads: the title, then the value with its unit, goal and meaning,
    /// or the reason there is none.
    private var accessibilitySummary: String {
        var parts = [HomeWidgetCopy.title(kind)]
        if let empty = reading.empty {
            parts.append(HomeWidgetCopy.emptyMessage(empty))
            return parts.joined(separator: ", ")
        }
        if let text = reading.text { parts.append(text) }
        if let date = reading.date, kind == .nextWorkout {
            parts.append(date.formatted(.dateTime.weekday(.wide).hour().minute().locale(locale)))
        }
        if let value = reading.value {
            parts.append([formatted(value), unitText].compactMap { $0 }.joined(separator: " "))
        }
        if let goal = reading.goal, reading.progress != nil {
            parts.append(String(localized: "widgetOfGoal \(formatted(goal))", bundle: .module))
        }
        if let change = reading.change { parts.append(signed(change)) }
        if let caption = reading.caption, kind != .nextWorkout { parts.append(HomeWidgetCopy.caption(caption)) }
        return parts.joined(separator: ", ")
    }
}

public extension HomeWidgetView where Accessory == EmptyView {
    init(kind: HomeCardKind, reading: HomeWidgetReading, width: HomeWidgetWidth, big: Bool = false) {
        self.init(kind: kind, reading: reading, width: width, big: big) { EmptyView() }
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

    private var icon: some View {
        Image(systemName: HomeWidgetCopy.icon(kind))
            .font(.caption.weight(.bold))
            .foregroundStyle(accent)
            .frame(width: 22, height: 22)
            .background(accent.opacity(0.15), in: Circle())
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
            .padding(HomeWidgetMetrics.padding(width))
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(palette.background,
                        in: RoundedRectangle(cornerRadius: HomeWidgetMetrics.cornerRadius, style: .continuous))
    }
}
