import SwiftUI
import Charts
import WellnessTrainer

/// Liquid Glass where the OS has it, the app's existing material elsewhere.
///
/// The package deploys to iOS 18 while the SDK is 26, so `glassEffect` has to be
/// availability-gated rather than assumed. `.regularMaterial` is what
/// `ChartCard` already uses, so the fallback is the app's normal look rather
/// than a downgrade.
struct GlassCardBackground: ViewModifier {
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .padding()
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        }
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(GlassCardBackground(cornerRadius: cornerRadius))
    }
}

/// The analytics view a coach gets for any period longer than a day.
///
/// A single day has one column per chart, which is a table pretending to be a
/// graph — so the day range keeps the list instead, and this appears only when
/// there is a trend to see.
public struct ClientChartsView: View {
    let dataset: ClientDataset
    let range: ActivityRange

    public init(dataset: ClientDataset, range: ActivityRange) {
        self.dataset = dataset
        self.range = range
    }

    /// Shared across every chart on the screen: touching a column in one
    /// highlights the same bucket in the others, so the calories, volume and
    /// sleep for a single day can be read together.
    @State private var selected: Date?

    private var granularity: SeriesGranularity { dataset.granularity(for: range) }

    /// Bucket width for the x-axis, so bars sit under their label.
    private var unit: Calendar.Component {
        switch granularity {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
    }

    /// Sleep and weight count: a client who only logs those still has a trend
    /// worth charting (TR-12).
    private func hasAnything(_ points: [ActivityDailyPoint]) -> Bool {
        points.contains {
            $0.assigned > 0 || $0.totalKcal > 0 || $0.volumeKg > 0
                || $0.sleepHours != nil || $0.weightKg != nil
        }
    }

    public var body: some View {
        // Computed once per render and handed to every chart. It used to be a
        // computed property re-evaluated 10+ times a frame, each call
        // re-walking the whole dataset (PERF-5).
        let points = dataset.series(in: range)
        VStack(spacing: 14) {
            if hasAnything(points) {
                adherenceChart(points)
                caloriesChart(points)
                volumeChart(points)
                sleepChart(points)
                weightChart(points)
            }
        }
    }

    private func selection(_ points: [ActivityDailyPoint], barCentered: Bool = true) -> ChartSelection {
        ChartSelection(
            selected: $selected, points: points, granularity: granularity,
            calendar: dataset.tzCalendar, barCentered: barCentered
        )
    }

    // MARK: - Adherence: done vs missed

    private func adherenceChart(_ points: [ActivityDailyPoint]) -> some View {
        chartCard("chartAdherenceTitle", "checklist") {
            Chart {
                ForEach(points) { p in
                    BarMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart, unit: unit),
                        y: .value(String(localized: "chartCompleted", bundle: .module), p.completed)
                    )
                    .foregroundStyle(by: .value(
                        String(localized: "chartLegend", bundle: .module),
                        String(localized: "chartCompleted", bundle: .module)
                    ))
                    .opacity(p.isPartial ? 0.45 : 1)
                    BarMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart, unit: unit),
                        y: .value(String(localized: "chartMissed", bundle: .module), p.missed)
                    )
                    .foregroundStyle(by: .value(
                        String(localized: "chartLegend", bundle: .module),
                        String(localized: "chartMissed", bundle: .module)
                    ))
                    .opacity(p.isPartial ? 0.45 : 1)
                }
            }
            .chartForegroundStyleScale([
                String(localized: "chartCompleted", bundle: .module): Color.green,
                String(localized: "chartMissed", bundle: .module): Color.red,
            ])
            .chartLegend(position: .bottom, spacing: 8)
            .frame(height: 170)
            .modifier(selection(points))
            .modifier(DateAxis(granularity: granularity))
        }
    }

    // MARK: - Calories, split by whether they were planned

    private func caloriesChart(_ points: [ActivityDailyPoint]) -> some View {
        chartCard("chartCaloriesTitle", "fork.knife") {
            Chart {
                ForEach(points) { p in
                    BarMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart, unit: unit),
                        y: .value(String(localized: "chartPlanned", bundle: .module), p.planKcal)
                    )
                    .foregroundStyle(by: .value(
                        String(localized: "chartLegend", bundle: .module),
                        String(localized: "chartPlanned", bundle: .module)
                    ))
                    .opacity(p.isPartial ? 0.45 : 1)
                    BarMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart, unit: unit),
                        y: .value(String(localized: "chartOffPlan", bundle: .module), p.offPlanKcal)
                    )
                    .foregroundStyle(by: .value(
                        String(localized: "chartLegend", bundle: .module),
                        String(localized: "chartOffPlan", bundle: .module)
                    ))
                    .opacity(p.isPartial ? 0.45 : 1)
                }
            }
            .chartForegroundStyleScale([
                String(localized: "chartPlanned", bundle: .module): Color.orange,
                String(localized: "chartOffPlan", bundle: .module): Color.blue,
            ])
            .chartLegend(position: .bottom, spacing: 8)
            .chartYAxisLabel(String(localized: "kcal", bundle: .module))
            .frame(height: 170)
            .modifier(selection(points))
            .modifier(DateAxis(granularity: granularity))
        }
    }

    // MARK: - Training volume

    private func volumeChart(_ points: [ActivityDailyPoint]) -> some View {
        chartCard("chartVolumeTitle", "dumbbell") {
            Chart(points) { p in
                BarMark(
                    x: .value(String(localized: "chartAxisDate", bundle: .module),
                              p.bucketStart, unit: unit),
                    y: .value(String(localized: "workoutVolume", bundle: .module), p.volumeKg)
                )
                .foregroundStyle(Color.indigo.gradient)
                .opacity(p.isPartial ? 0.45 : 1)
            }
            .chartYAxisLabel(String(localized: "kg", bundle: .module))
            .frame(height: 150)
            .modifier(selection(points))
            .modifier(DateAxis(granularity: granularity))
        }
    }

    // MARK: - Sleep, against the goal

    @ViewBuilder
    private func sleepChart(_ points: [ActivityDailyPoint]) -> some View {
        let sleepPoints = points.filter { $0.sleepHours != nil }
        if !sleepPoints.isEmpty {
            chartCard("chartSleepTitle", "moon.zzz") {
                Chart {
                    ForEach(sleepPoints) { p in
                        BarMark(
                            x: .value(String(localized: "chartAxisDate", bundle: .module),
                                      p.bucketStart, unit: unit),
                            y: .value(String(localized: "hoursUnit", bundle: .module),
                                      p.sleepHours ?? 0)
                        )
                        .foregroundStyle(Color.purple.gradient)
                        .opacity(p.isPartial ? 0.45 : 1)
                    }
                    // The goal line is what turns a row of bars into a judgement.
                    RuleMark(y: .value(String(localized: "sleepGoal", bundle: .module),
                                       dataset.effectiveSleepGoalHours))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.secondary)
                }
                .chartYAxisLabel(String(localized: "hoursUnit", bundle: .module))
                .frame(height: 150)
            .modifier(selection(points))
                .modifier(DateAxis(granularity: granularity))
            }
        }
    }

    // MARK: - Body weight

    @ViewBuilder
    private func weightChart(_ points: [ActivityDailyPoint]) -> some View {
        let weightPoints = points.filter { $0.weightKg != nil }
        if weightPoints.count >= 2 {
            chartCard("chartWeightTitle", "scalemass") {
                Chart(weightPoints) { p in
                    LineMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart),
                        y: .value(String(localized: "kg", bundle: .module), p.weightKg ?? 0)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Color.teal)
                    PointMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart),
                        y: .value(String(localized: "kg", bundle: .module), p.weightKg ?? 0)
                    )
                    .foregroundStyle(Color.teal)
                }
                // Never zero-based: a 2 kg change on a 0–80 axis is invisible,
                // and that change is the entire question.
                .chartYScale(domain: weightDomain(weightPoints))
                .chartYAxisLabel(String(localized: "kg", bundle: .module))
                .frame(height: 150)
            .modifier(selection(points, barCentered: false))
                .modifier(DateAxis(granularity: granularity))
            }
        }
    }

    private func weightDomain(_ pts: [ActivityDailyPoint]) -> ClosedRange<Double> {
        let values = pts.compactMap(\.weightKg)
        guard let lo = values.min(), let hi = values.max() else { return 0...100 }
        let pad = max((hi - lo) * 0.25, 0.5)
        return (lo - pad)...(hi + pad)
    }

    // MARK: - Shell

    private func chartCard<Content: View>(
        _ titleKey: LocalizedStringKey, _ icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundStyle(.secondary)
                Text(titleKey, bundle: .module).font(.headline)
                Spacer()
                Text(granularity.labelKey, bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content()
        }
        .glassCard()
    }
}

/// Axis labels that match the bucket size — dates for days, week starts for
/// weeks, month names for months. A daily formatter on a year of data prints
/// 365 unreadable labels.
private struct DateAxis: ViewModifier {
    let granularity: SeriesGranularity

    func body(content: Content) -> some View {
        switch granularity {
        case .daily:
            content.chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
        case .weekly:
            content.chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
        case .monthly:
            content.chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
        }
    }
}

extension SeriesGranularity {
    var calendarComponent: Calendar.Component {
        switch self {
        case .daily:   .day
        case .weekly:  .weekOfYear
        case .monthly: .month
        }
    }

    var labelKey: LocalizedStringKey {
        switch self {
        case .daily:   "granularityDaily"
        case .weekly:  "granularityWeekly"
        case .monthly: "granularityMonthly"
        }
    }
}


// MARK: - Selection: hover, tap and press

/// Adds a scrubbable detail readout to any of the charts.
///
/// Touch and pointer are both handled by one hit-testable layer over the plot.
/// The pointer half used to hang off an empty, zero-size `ZStack`, so hover
/// never started on iPad trackpad or Apple Pencil (TR-10).
private struct ChartSelection: ViewModifier {
    @Binding var selected: Date?
    let points: [ActivityDailyPoint]
    let granularity: SeriesGranularity
    let calendar: Calendar
    /// Bars occupy `[start, next start)`, so their centre is the marker; a line
    /// chart's points sit exactly on `bucketStart`.
    let barCentered: Bool

    private var selectedPoint: ActivityDailyPoint? {
        selected.flatMap { points.nearest(to: $0) }
    }

    /// Where along the plot's x-axis the point's marker belongs, or nil when it
    /// falls outside this chart's own domain (the sleep and weight charts plot
    /// fewer columns than the shared selection can name — TR-11).
    private func markerOffset(for point: ActivityDailyPoint, in proxy: ChartProxy, plotWidth: CGFloat) -> CGFloat? {
        guard let x0 = proxy.position(forX: point.bucketStart) else { return nil }
        var x = x0
        if barCentered,
           let end = calendar.date(byAdding: granularity.calendarComponent, value: 1, to: point.bucketStart),
           let x1 = proxy.position(forX: end) {
            x = (x0 + x1) / 2
        }
        return (0...plotWidth).contains(x) ? x : nil
    }

    func body(content: Content) -> some View {
        content
            .chartOverlay { proxy in
                GeometryReader { geo in
                    let plot = proxy.plotFrame.map { geo[$0] }
                    ZStack(alignment: .topLeading) {
                        // The interaction surface. It fills the plot, so hover
                        // and drag have something to land on.
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                            .onContinuousHover { phase in
                                guard let plot else { return }
                                switch phase {
                                case let .active(location):
                                    selected = proxy.value(atX: location.x - plot.origin.x, as: Date.self)
                                case .ended:
                                    selected = nil
                                }
                            }
                            .gesture(
                                DragGesture(minimumDistance: 0).onChanged { value in
                                    guard let plot else { return }
                                    selected = proxy.value(
                                        atX: value.location.x - plot.origin.x, as: Date.self)
                                }
                            )

                        if let point = selectedPoint, let plot,
                           let x = markerOffset(for: point, in: proxy, plotWidth: plot.width) {
                            let markerX = plot.origin.x + x

                            // Drawn in the overlay rather than as a RuleMark so
                            // one implementation serves every chart.
                            Rectangle()
                                .fill(.secondary.opacity(0.45))
                                .frame(width: 1, height: plot.height)
                                .position(x: markerX, y: plot.midY)
                                .allowsHitTesting(false)

                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 7, height: 7)
                                .position(x: markerX, y: plot.minY)
                                .allowsHitTesting(false)

                            SelectionCallout(point: point, granularity: granularity, calendar: calendar)
                                .frame(width: 168, alignment: .leading)
                                // Clamp inside the plot so a column at either
                                // edge does not push the card off screen.
                                .position(
                                    x: min(max(markerX, plot.minX + 84), plot.maxX - 84),
                                    y: plot.minY + 4
                                )
                                .allowsHitTesting(false)
                                .transition(.opacity)
                        }
                    }
                    .clipped()
                }
            }
            .animation(.easeOut(duration: 0.12), value: selected)
            // A light tap as the selection moves between columns, so scrubbing
            // by touch tells you when you have crossed into the next bucket.
            .sensoryFeedback(.selection, trigger: selectedPoint?.bucketStart)
    }
}

/// The detail card. Shows every metric for the bucket, not just the one whose
/// chart was touched — the point of scrubbing is to see how a day's training,
/// eating and sleep line up.
private struct SelectionCallout: View {
    let point: ActivityDailyPoint
    let granularity: SeriesGranularity
    let calendar: Calendar

    private var dateText: String {
        switch granularity {
        case .daily:
            return point.bucketStart.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .weekly:
            // The days actually covered: a partial week at the edge of the
            // window is not labelled as a full seven (TR-6).
            let last = calendar.date(byAdding: .day, value: -1, to: point.coveredEndExclusive)
                ?? point.coveredEndExclusive
            let fmt = Date.FormatStyle.dateTime.day().month(.abbreviated)
            return "\(point.coveredStart.formatted(fmt)) – \(last.formatted(fmt))"
        case .monthly:
            return point.bucketStart.formatted(.dateTime.month(.wide).year())
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(dateText)
                .font(.caption2.weight(.semibold))
            if point.assigned > 0 {
                line("chartAdherenceTitle",
                     "\(point.completed)/\(point.assigned)", .green)
            }
            if point.planKcal > 0 || point.offPlanKcal > 0 {
                line("chartPlanned",
                     "\(Int(point.planKcal)) \(String(localized: "kcal", bundle: .module))", .orange)
            }
            if point.offPlanKcal > 0 {
                line("chartOffPlan",
                     "\(Int(point.offPlanKcal)) \(String(localized: "kcal", bundle: .module))", .blue)
            }
            if point.volumeKg > 0 {
                line("chartVolumeTitle",
                     "\(Int(point.volumeKg)) \(String(localized: "kg", bundle: .module))", .indigo)
            }
            if let h = point.sleepHours {
                line("chartSleepTitle",
                     String(format: "%.1f", h) + " " + String(localized: "hoursShort", bundle: .module),
                     .purple)
            }
            if let w = point.weightKg {
                line("chartWeightTitle",
                     String(format: "%.1f", w) + " " + String(localized: "kg", bundle: .module), .teal)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(.separator.opacity(0.6), lineWidth: 0.5)
        )
        .shadow(radius: 3, y: 1)
    }

    private func line(_ key: LocalizedStringKey, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(tint).frame(width: 5, height: 5)
            Text(key, bundle: .module)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.caption2.monospacedDigit().weight(.medium))
        }
    }
}
