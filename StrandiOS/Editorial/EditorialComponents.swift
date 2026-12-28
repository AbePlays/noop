#if os(iOS)
import SwiftUI

/// Horizontal hairline rule matching the Editorial × Swiss prototype.
struct EditorialRule: View {
    @Environment(\.editorialPalette) private var palette
    var strong: Bool = false

    var body: some View {
        Rectangle()
            .fill(strong ? palette.strongRule : palette.rule)
            .frame(height: strong ? EditorialLayout.strongRule : EditorialLayout.hairline)
    }
}

/// Vertical hairline rule for 2×2 vitals grid cells.
struct EditorialVerticalRule: View {
    @Environment(\.editorialPalette) private var palette

    var body: some View {
        Rectangle()
            .fill(palette.rule)
            .frame(width: EditorialLayout.hairline)
    }
}

/// Uppercase tracked monospace micro-label.
struct EditorialKicker: View {
    @Environment(\.editorialPalette) private var palette
    let text: String
    var color: Color? = nil

    var body: some View {
        Text(text.uppercased())
            .font(EditorialType.kicker)
            .tracking(0.85)
            .foregroundStyle(color ?? palette.mutedInk)
            .lineLimit(1)
    }
}

/// Proportional sleep stage bar (real hypnogram slices when available, else nightly totals).
struct EditorialStageBar: View {
    @Environment(\.editorialPalette) private var palette
    let slices: [StageSlice]
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let totalGap = CGFloat(max(0, slices.count - 1)) * (slices.count > 12 ? 0.5 : 1.5)
            let available = max(1, geo.size.width - totalGap)
            HStack(spacing: slices.count > 12 ? 0.5 : 1.5) {
                ForEach(slices) { slice in
                    Rectangle()
                        .fill(color(for: slice.stage))
                        .frame(width: max(1, available * CGFloat(slice.fraction)), height: height)
                }
            }
        }
        .frame(height: height)
    }

    private func color(for stage: StageSlice.Stage) -> Color {
        switch stage {
        case .deep: return palette.sage
        case .light: return palette.sageSoft
        case .rem: return palette.amber
        case .wake: return palette.track
        }
    }
}

/// Crisp inline SVG-style polyline sparkline with an end-cap dot on the latest value.
struct EditorialSparkline: View {
    let values: [Double]
    let color: Color
    var lineWidth: CGFloat = 1.4
    var showEndDot: Bool = true

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let minVal = values.min() ?? 0
            let maxVal = values.max() ?? 1
            let span = max(maxVal - minVal, 1e-6)
            let padX: CGFloat = showEndDot ? 2.5 : 1
            let padY: CGFloat = 3

            if values.count >= 2 {
                let points: [CGPoint] = values.enumerated().map { idx, val in
                    let x = padX + (CGFloat(idx) / CGFloat(values.count - 1)) * max(1, w - padX * 2)
                    let y = h - padY - CGFloat((val - minVal) / span) * max(1, h - padY * 2)
                    return CGPoint(x: x, y: y)
                }
                ZStack {
                    Path { path in
                        path.move(to: points[0])
                        for pt in points.dropFirst() {
                            path.addLine(to: pt)
                        }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))

                    if showEndDot, let last = points.last {
                        Circle()
                            .fill(color)
                            .frame(width: 4.5, height: 4.5)
                            .position(last)
                    }
                }
            } else if values.count == 1 {
                Circle()
                    .fill(color)
                    .frame(width: 4.5, height: 4.5)
                    .position(x: w / 2, y: h / 2)
            }
        }
    }
}

/// Horizontal IQR personal baseline bar:
/// light track = full window extent, shaded band = Q1–Q3 normal range,
/// thin tick = median, crisp marker = today's reading.
struct EditorialRangeBandBar: View {
    @Environment(\.editorialPalette) private var palette
    let baseline: PersonalBaseline
    let accentColor: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let q1X = w * CGFloat(baseline.q1Position)
            let q3X = w * CGFloat(baseline.q3Position)
            let medX = w * CGFloat(baseline.medianPosition)

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(palette.track)
                    .frame(height: 7)

                Rectangle()
                    .fill(palette.band)
                    .frame(width: max(4, q3X - q1X), height: 7)
                    .offset(x: q1X)

                Rectangle()
                    .fill(palette.mutedInk.opacity(0.75))
                    .frame(width: 1, height: 11)
                    .offset(x: medX)

                if let curPos = baseline.currentPosition {
                    Rectangle()
                        .fill(accentColor)
                        .frame(width: 4, height: 13)
                        .offset(x: max(0, min(w - 4, w * CGFloat(curPos) - 2)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 14)
    }
}

/// Minimal top status bar: strap battery/link state on the left, tone toggle + overflow menu on the right.
struct EditorialTopBar: View {
    @Environment(\.editorialPalette) private var palette
    let deviceLabel: String
    let batteryText: String?
    let statusText: String
    let isConnected: Bool
    let isSyncing: Bool
    let tone: EditorialTone
    let onToggleTone: () -> Void
    let onSync: () -> Void
    let onOpenDevices: () -> Void
    let onOpenLive: () -> Void
    let onOpenSettings: () -> Void
    let onSwitchToClassic: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isSyncing ? palette.amber : (isConnected ? palette.sage : palette.mutedInk.opacity(0.5)))
                    .frame(width: 5.5, height: 5.5)

                Text(deviceLabel.uppercased())
                    .font(EditorialType.kicker)
                    .tracking(0.6)
                    .foregroundStyle(palette.mutedInk)

                if let batteryText {
                    Text("·")
                        .font(EditorialType.kicker)
                        .foregroundStyle(palette.mutedInk)
                    Text(batteryText)
                        .font(EditorialType.micro)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                }
            }

            Spacer(minLength: 8)

            Text(statusText.uppercased())
                .font(EditorialType.kicker)
                .tracking(0.5)
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)

            Button(action: onToggleTone) {
                Image(systemName: tone == .daylight ? "moon" : "sun.max")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(palette.mutedInk)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tone == .daylight ? "Switch to Night Ink" : "Switch to Daylight")

            Menu {
                Button("Sync strap now", systemImage: "arrow.clockwise", action: onSync)
                Button("Live heart rate", systemImage: "waveform.path.ecg", action: onOpenLive)
                Button("Devices & pairing", systemImage: "dot.radiowaves.left.and.right", action: onOpenDevices)
                Button("Settings", systemImage: "gearshape", action: onOpenSettings)
                Divider()
                Button("Switch to Classic NOOP UI", systemImage: "rectangle.on.rectangle", action: onSwitchToClassic)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More actions")
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { EditorialRule() }
    }
}

/// Hairline 4-tab bar with a single crisp sage top indicator line.
struct EditorialTabBar: View {
    @Environment(\.editorialPalette) private var palette
    @Binding var selectedTab: EditorialTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(EditorialTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(isSelected ? palette.sage : Color.clear)
                            .frame(height: 2)
                        Text(tab.label.uppercased())
                            .font(EditorialType.micro)
                            .tracking(0.8)
                            .foregroundStyle(isSelected ? palette.ink : palette.mutedInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: EditorialLayout.tabBarHeight - 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(palette.background)
        .overlay(alignment: .top) { EditorialRule() }
    }
}
#endif
