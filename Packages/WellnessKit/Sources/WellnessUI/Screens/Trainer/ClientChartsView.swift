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

    private var points: [ActivityDailyPoint] { dataset.series(in: range) }
    private var granularity: SeriesGranularity { dataset.granularity(for: range) }

    /// Bucket width for the x-axis, so bars sit under their label.
    private var unit: Calendar.Component {
        switch granularity {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
    }

    private var hasAnything: Bool {
        points.contains { $0.assigned > 0 || $0.totalKcal > 0 || $0.volumeKg > 0 }
    }

    public var body: some View {
        VStack(spacing: 14) {
            if hasAnything {
                adherenceChart
                caloriesChart
                volumeChart
                sleepChart
                weightChart
            }
        }
    }

    // MARK: - Adherence: done vs missed

    private var adherenceChart: some View {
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
                    BarMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart, unit: unit),
                        y: .value(String(localized: "chartMissed", bundle: .module), p.missed)
                    )
                    .foregroundStyle(by: .value(
                        String(localized: "chartLegend", bundle: .module),
                        String(localized: "chartMissed", bundle: .module)
                    ))
                }
            }
            .chartForegroundStyleScale([
                String(localized: "chartCompleted", bundle: .module): Color.green,
                String(localized: "chartMissed", bundle: .module): Color.red,
            ])
            .chartLegend(position: .bottom, spacing: 8)
            .frame(height: 170)
            .modifier(DateAxis(granularity: granularity))
        }
    }

    // MARK: - Calories, split by whether they were planned

    private var caloriesChart: some View {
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
                    BarMark(
                        x: .value(String(localized: "chartAxisDate", bundle: .module),
                                  p.bucketStart, unit: unit),
                        y: .value(String(localized: "chartOffPlan", bundle: .module), p.offPlanKcal)
                    )
                    .foregroundStyle(by: .value(
                        String(localized: "chartLegend", bundle: .module),
                        String(localized: "chartOffPlan", bundle: .module)
                    ))
                }
            }
            .chartForegroundStyleScale([
                String(localized: "chartPlanned", bundle: .module): Color.orange,
                String(localized: "chartOffPlan", bundle: .module): Color.blue,
            ])
            .chartLegend(position: .bottom, spacing: 8)
            .chartYAxisLabel(String(localized: "kcal", bundle: .module))
            .frame(height: 170)
            .modifier(DateAxis(granularity: granularity))
        }
    }

    // MARK: - Training volume

    private var volumeChart: some View {
        chartCard("chartVolumeTitle", "dumbbell") {
            Chart(points) { p in
                BarMark(
                    x: .value(String(localized: "chartAxisDate", bundle: .module),
                              p.bucketStart, unit: unit),
                    y: .value(String(localized: "workoutVolume", bundle: .module), p.volumeKg)
                )
                .foregroundStyle(Color.indigo.gradient)
            }
            .chartYAxisLabel(String(localized: "kg", bundle: .module))
            .frame(height: 150)
            .modifier(DateAxis(granularity: granularity))
        }
    }

    // MARK: - Sleep, against the goal

    @ViewBuilder
    private var sleepChart: some View {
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
                    }
                    // The goal line is what turns a row of bars into a judgement.
                    RuleMark(y: .value(String(localized: "sleepGoal", bundle: .module), 8.0))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(.secondary)
                }
                .chartYAxisLabel(String(localized: "hoursUnit", bundle: .module))
                .frame(height: 150)
                .modifier(DateAxis(granularity: granularity))
            }
        }
    }

    // MARK: - Body weight

    @ViewBuilder
    private var weightChart: some View {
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
    var labelKey: LocalizedStringKey {
        switch self {
        case .daily:   "granularityDaily"
        case .weekly:  "granularityWeekly"
        case .monthly: "granularityMonthly"
        }
    }
}
