#if os(iOS)
import SwiftUI

/// Archive focuses on one period trend at a time and keeps a direct path back to any day.
struct ArchiveIndexView: View {
    @Environment(\.editorialPalette) private var palette
    let summary: DaySummary?
    let summaries: [DaySummary]
    let recentSummaries: [DaySummary]
    @Binding var window: EditorialWindow
    let onSelectDay: (String) -> Void
    let onRefresh: () async -> Void

    @State private var selectedMetric: ArchiveMetric = .recovery
    @State private var selectedChartDayKey: String?

    private var periodSummaries: [DaySummary] {
        guard let summary,
              let endIndex = summaries.firstIndex(where: { $0.dayKey == summary.dayKey }) else {
            return Array(summaries.suffix(window.rawValue))
        }
        return Array(summaries[...endIndex].suffix(window.rawValue))
    }

    private var previousPeriodSummaries: [DaySummary] {
        guard let first = periodSummaries.first,
              let startIndex = summaries.firstIndex(where: { $0.dayKey == first.dayKey }),
              startIndex > 0 else { return [] }
        let count = periodSummaries.count
        let previousStart = max(0, startIndex - count)
        return Array(summaries[previousStart..<startIndex])
    }

    private var chartPoints: [ArchiveChartPoint] {
        periodSummaries.map { ArchiveChartPoint(day: $0, value: selectedMetric.value(in: $0)) }
    }

    private var selectedChartPoint: ArchiveChartPoint? {
        chartPoints.first(where: { $0.id == selectedChartDayKey }) ?? chartPoints.last
    }

    private var averageRecovery: Double? {
        average(in: periodSummaries, metric: .recovery)
    }

    private var recoveryChange: Double? {
        guard let current = averageRecovery,
              let previous = average(in: previousPeriodSummaries, metric: .recovery) else { return nil }
        return current - previous
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                EditorialRule(strong: true)
                periodSummary
                metricAverages
                EditorialRule()
                metricSelector
                trendChart
                selectedDayCard
                recentDaysSection
                    .padding(.top, 14)
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 18)
        }
        .background(palette.background)
        .refreshable {
            await onRefresh()
        }
        .onChange(of: window) { _, _ in
            selectedChartDayKey = nil
        }
        .onChange(of: summary?.dayKey) { _, _ in
            selectedChartDayKey = nil
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorialKicker(text: "Archive · \(window.rawValue)-day view")
            Text("The last \(window.rawValue == 7 ? "week" : (window.rawValue == 14 ? "two weeks" : "month")).")
                .font(EditorialType.screenTitle)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("Explore one measure at a time, then open a day for its full story.")
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                ForEach(EditorialWindow.allCases) { option in
                    let isSelected = window == option
                    Button {
                        window = option
                    } label: {
                        Text(option.label)
                            .font(EditorialType.micro)
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? palette.ink : palette.mutedInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .overlay {
                                Rectangle()
                                    .stroke(isSelected ? palette.ink : palette.rule, lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
        .padding(.bottom, 2)
    }

    private var periodSummary: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(averageRecovery.map { "\(Int($0.rounded()))%" } ?? "—")
                    .font(EditorialType.archiveBig)
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                    .contentTransition(.numericText())
                EditorialKicker(text: "Average recovery · \(window.rawValue) days")
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 3) {
                if let recoveryChange {
                    let roundedChange = Int(recoveryChange.rounded())
                    Text("\(roundedChange > 0 ? "↑" : (roundedChange < 0 ? "↓" : "→")) \(abs(roundedChange)) pts")
                        .font(EditorialType.deltaMono)
                        .monospacedDigit()
                        .foregroundStyle(roundedChange > 0 ? palette.sage : (roundedChange < 0 ? palette.hot : palette.mutedInk))
                    Text("vs previous \(window.rawValue) days")
                        .font(EditorialType.micro)
                        .foregroundStyle(palette.mutedInk)
                        .multilineTextAlignment(.trailing)
                } else {
                    Text("No prior period")
                        .font(EditorialType.micro)
                        .foregroundStyle(palette.mutedInk)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.paper)
    }

    private var metricAverages: some View {
        HStack(alignment: .top, spacing: 0) {
            averageCell(title: "Avg sleep", text: formattedAverage(.sleep))
            EditorialVerticalRule()
                .padding(.horizontal, 9)
            averageCell(title: "Avg HRV", text: formattedAverage(.hrv))
            EditorialVerticalRule()
                .padding(.horizontal, 9)
            averageCell(title: "Avg strain", text: formattedAverage(.strain))
        }
        .padding(.vertical, 12)
    }

    private func averageCell(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            EditorialKicker(text: title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(text)
                .font(EditorialType.dataMono)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metricSelector: some View {
        HStack(spacing: 6) {
            ForEach(ArchiveMetric.allCases) { metric in
                let isSelected = selectedMetric == metric
                Button {
                    selectedMetric = metric
                    selectedChartDayKey = nil
                } label: {
                    Text(metric.label.uppercased())
                        .font(EditorialType.scaleMono.weight(.medium))
                        .tracking(0.25)
                        .foregroundStyle(isSelected ? palette.sage : palette.mutedInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(isSelected ? palette.sage.opacity(0.06) : Color.clear)
                        .overlay {
                            Rectangle()
                                .stroke(isSelected ? palette.sage : palette.rule, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var trendChart: some View {
        ArchiveTrendChart(
            points: chartPoints,
            previousAverage: average(in: previousPeriodSummaries, metric: selectedMetric),
            selectedDayKey: selectedChartPoint?.id,
            color: color(for: selectedMetric),
            metricLabel: selectedMetric.label,
            valueLabel: { selectedMetric.formatted($0) },
            onSelect: { selectedChartDayKey = $0 }
        )
        .padding(10)
        .background(palette.paper)
        .overlay {
            Rectangle()
                .stroke(palette.rule, lineWidth: 1)
        }
    }

    @ViewBuilder
    private var selectedDayCard: some View {
        if let point = selectedChartPoint {
            Button {
                onSelectDay(point.id)
            } label: {
                HStack(spacing: 9) {
                    VStack(alignment: .leading, spacing: 2) {
                        EditorialKicker(text: point.day.upperDateLabel)
                        Text(point.day.recoveryPct.map { "\($0)%" } ?? "—")
                            .font(.system(size: 21, weight: .regular, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(recoveryColor(point.day.recoveryPct))
                    }
                    .frame(minWidth: 56, alignment: .leading)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Sleep \(point.day.sleep?.totalLabel ?? "—")")
                        Text("HRV \(point.day.signals[.hrv].map { "\($0.formattedValue) ms" } ?? "—")")
                    }
                    .font(EditorialType.micro)
                    .monospacedDigit()
                    .foregroundStyle(palette.mutedInk)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text("OPEN DAY →")
                        .font(EditorialType.scaleMono)
                        .tracking(0.2)
                        .foregroundStyle(palette.ink)
                        .fixedSize()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.paper)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(palette.sage)
                        .frame(width: 2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(point.day.shortDateLabel), recovery \(point.day.recoveryPct.map { "\($0) percent" } ?? "unavailable")")
            .padding(.top, 10)
        }
    }

    private var recentDaysSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                EditorialKicker(text: "Recent days")
                Spacer()
                EditorialKicker(text: "Select to open")
            }

            if recentSummaries.isEmpty {
                Text("No historical days available yet.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.vertical, 8)
            } else {
                ForEach(recentSummaries.prefix(7)) { day in
                    let isActive = day.dayKey == selectedChartPoint?.id
                    Button {
                        onSelectDay(day.dayKey)
                    } label: {
                        HStack(spacing: 7) {
                            Text(day.upperDateLabel)
                                .frame(width: 68, alignment: .leading)
                            Text("Sleep \(day.sleep?.totalLabel ?? "—")")
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(day.signals[.hrv].map { "\($0.formattedValue) ms" } ?? "—")
                                .frame(width: 46, alignment: .trailing)
                            Text(day.recoveryPct.map { "\($0)%" } ?? "—")
                                .foregroundStyle(recoveryColor(day.recoveryPct))
                                .frame(width: 38, alignment: .trailing)
                        }
                        .font(EditorialType.micro)
                        .monospacedDigit()
                        .foregroundStyle(isActive ? palette.ink : palette.mutedInk)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 9)
                        .background(isActive ? palette.paper : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open \(day.shortDateLabel), sleep \(day.sleep?.totalLabel ?? "unavailable"), HRV \(day.signals[.hrv].map { "\($0.formattedValue) milliseconds" } ?? "unavailable"), recovery \(day.recoveryPct.map { "\($0) percent" } ?? "unavailable")")
                    EditorialRule()
                }
            }
        }
        .padding(.top, 4)
    }

    private func average(in days: [DaySummary], metric: ArchiveMetric) -> Double? {
        let values = days.compactMap { metric.value(in: $0) }
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private func formattedAverage(_ metric: ArchiveMetric) -> String {
        guard let value = average(in: periodSummaries, metric: metric) else { return "—" }
        return metric.formatted(value)
    }

    private func color(for metric: ArchiveMetric) -> Color {
        switch metric {
        case .recovery, .hrv: return palette.sage
        case .sleep: return palette.slate
        case .strain: return palette.amber
        }
    }

    private func recoveryColor(_ pct: Int?) -> Color {
        guard let pct else { return palette.mutedInk }
        if pct >= 70 { return palette.sage }
        if pct >= 45 { return palette.amber }
        return palette.hot
    }
}

private enum ArchiveMetric: String, CaseIterable, Identifiable {
    case recovery
    case sleep
    case hrv
    case strain

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recovery: return "Recovery"
        case .sleep: return "Sleep"
        case .hrv: return "HRV"
        case .strain: return "Strain"
        }
    }

    func value(in day: DaySummary) -> Double? {
        switch self {
        case .recovery: return day.recoveryPct.map(Double.init)
        case .sleep: return day.sleep?.totalMinutes
        case .hrv: return day.signals[.hrv]?.value
        case .strain: return day.signals[.strain]?.value
        }
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .recovery: return "\(Int(value.rounded()))%"
        case .sleep: return EditorialMath.formatDuration(minutes: value)
        case .hrv: return "\(Int(value.rounded())) ms"
        case .strain: return String(format: "%.1f", value)
        }
    }
}

private struct ArchiveChartPoint: Identifiable {
    let day: DaySummary
    let value: Double?

    var id: String { day.dayKey }
}

private struct ArchiveTrendChart: View {
    @Environment(\.editorialPalette) private var palette
    let points: [ArchiveChartPoint]
    let previousAverage: Double?
    let selectedDayKey: String?
    let color: Color
    let metricLabel: String
    let valueLabel: (Double) -> String
    let onSelect: (String) -> Void

    private var values: [Double] { points.compactMap(\.value) }
    private var selectedPoint: ArchiveChartPoint? {
        points.first(where: { $0.id == selectedDayKey })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 4) {
                    Text(selectedPoint.map { $0.id == points.last?.id ? "Latest" : $0.day.shortDateLabel } ?? "Daily")
                        .foregroundStyle(palette.ink)
                    Text("· \(selectedPoint?.value.map(valueLabel) ?? "No reading")")
                        .foregroundStyle(palette.mutedInk)
                }
                .font(EditorialType.micro)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(axisRangeLabel)
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
            }

            GeometryReader { geometry in
                let size = geometry.size
                let range = valueRange
                let plottedPoints = normalizedPoints(in: size, range: range)

                ZStack {
                    Path { path in
                        for fraction in [0.2, 0.47, 0.74, 1.0] {
                            let y = size.height * fraction
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: size.width, y: y))
                        }
                    }
                    .stroke(palette.rule.opacity(0.8), lineWidth: 0.7)

                    if let previousAverage {
                        let y = yPosition(previousAverage, height: size.height, range: range)
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: size.width, y: y))
                        }
                        .stroke(palette.amber, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }

                    linePath(plottedPoints, width: size.width)
                        .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))

                    if let selectedPoint,
                       let index = points.firstIndex(where: { $0.id == selectedPoint.id }),
                       let value = selectedPoint.value,
                       points.count > 0 {
                        let x = xPosition(index, count: points.count, width: size.width)
                        let y = yPosition(value, height: size.height, range: range)
                        Path { path in
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: size.height))
                        }
                        .stroke(color.opacity(0.35), lineWidth: 1)
                        Circle()
                            .fill(color)
                            .overlay(Circle().stroke(palette.paper, lineWidth: 2))
                            .frame(width: 9, height: 9)
                            .position(x: x, y: y)
                    }
                }
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard abs(gesture.translation.width) >= abs(gesture.translation.height) else { return }
                            guard !points.isEmpty else { return }
                            let progress = min(1, max(0, gesture.location.x / max(size.width, 1)))
                            let index = Int((progress * CGFloat(max(points.count - 1, 0))).rounded())
                            onSelect(points[index].id)
                        }
                )
            }
            .frame(height: 112)

            HStack {
                Text(axisDate(points.first))
                Spacer()
                Text(axisDate(points.dropFirst(points.count / 2).first))
                Spacer()
                Text(axisDate(points.last))
            }
            .font(EditorialType.scaleMono)
            .foregroundStyle(palette.mutedInk)

            HStack(spacing: 12) {
                legendItem(color: color, label: "Daily \(metricLabel)")
                if previousAverage != nil {
                    HStack(spacing: 4) {
                        Rectangle()
                            .fill(palette.amber)
                            .frame(width: 11, height: 1)
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(palette.paper)
                                    .frame(width: 2)
                            }
                        Text("Previous-period avg")
                            .foregroundStyle(palette.mutedInk)
                    }
                }
            }
            .font(EditorialType.scaleMono)
            .padding(.top, 2)
        }
    }

    private var valueRange: ClosedRange<Double> {
        let allValues = values + (previousAverage.map { [$0] } ?? [])
        guard let minValue = allValues.min(), let maxValue = allValues.max() else { return 0...1 }
        let span = max(maxValue - minValue, 1)
        let padding = span * 0.12
        return (minValue - padding)...(maxValue + padding)
    }

    private var axisRangeLabel: String {
        guard let lower = values.min(), let upper = values.max() else { return "—" }
        return "\(valueLabel(lower))–\(valueLabel(upper))"
    }

    private func normalizedPoints(in size: CGSize, range: ClosedRange<Double>) -> [(Int, Double)] {
        points.enumerated().compactMap { index, point in
            guard let value = point.value else { return nil }
            return (index, yPosition(value, height: size.height, range: range))
        }
    }

    private func linePath(_ plottedPoints: [(Int, Double)], width: CGFloat) -> Path {
        Path { path in
            var previousIndex: Int?
            for (index, y) in plottedPoints {
                let x = xPosition(index, count: points.count, width: width)
                if let previousIndex, index == previousIndex + 1 {
                    path.addLine(to: CGPoint(x: x, y: y))
                } else {
                    path.move(to: CGPoint(x: x, y: y))
                }
                previousIndex = index
            }
        }
    }

    private func xPosition(_ index: Int, count: Int, width: CGFloat) -> CGFloat {
        guard count > 1 else { return width / 2 }
        return CGFloat(index) / CGFloat(count - 1) * width
    }

    private func yPosition(_ value: Double, height: CGFloat, range: ClosedRange<Double>) -> CGFloat {
        let span = max(range.upperBound - range.lowerBound, 1e-6)
        let fraction = (value - range.lowerBound) / span
        return height - CGFloat(fraction) * (height - 12) - 6
    }

    private func axisDate(_ point: ArchiveChartPoint?) -> String {
        guard let point else { return "—" }
        return point.day.upperDateLabel.split(separator: " ").suffix(2).joined(separator: " ")
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color)
                .frame(width: 11, height: 2)
            Text(label)
                .foregroundStyle(palette.mutedInk)
        }
    }
}
#endif
