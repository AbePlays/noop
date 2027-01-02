#if os(iOS)
import SwiftUI
import StrandAnalytics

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

/// Shared hierarchy for pages led by a title and short explanation.
struct EditorialPageHeading: View {
    @Environment(\.editorialPalette) private var palette
    let kicker: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: EditorialLayout.headingGap) {
            EditorialKicker(text: kicker)
            Text(title)
                .font(EditorialType.screenTitle)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct EditorialSectionHeading: View {
    @Environment(\.editorialPalette) private var palette
    let title: String
    var detail: String? = nil
    var detailColor: Color? = nil
    var bottomInset: CGFloat = 0

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: EditorialLayout.headingGap) {
            EditorialKicker(text: title)
            Spacer(minLength: EditorialLayout.headingGap)
            if let detail {
                EditorialKicker(text: detail, color: detailColor ?? palette.mutedInk)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.bottom, bottomInset)
    }
}

struct EditorialChoiceButton: View {
    @Environment(\.editorialPalette) private var palette
    let title: String
    let isSelected: Bool
    var accessibilityLabel: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(EditorialType.micro.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(isSelected ? palette.sage : palette.mutedInk)
                .padding(.horizontal, 10)
                .frame(minHeight: EditorialLayout.controlHitTarget)
                .background(isSelected ? palette.sage.opacity(0.08) : .clear)
                .overlay {
                    Rectangle()
                        .stroke(isSelected ? palette.sage : palette.rule, lineWidth: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel ?? title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct EditorialDateStepper: View {
    @Environment(\.editorialPalette) private var palette
    let canStepBack: Bool
    let canStepForward: Bool
    let previousLabel: String
    let nextLabel: String
    let onStepBack: () -> Void
    let onStepForward: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            stepButton(
                symbol: "chevron.left",
                enabled: canStepBack,
                label: previousLabel,
                action: onStepBack
            )
            stepButton(
                symbol: "chevron.right",
                enabled: canStepForward,
                label: nextLabel,
                action: onStepForward
            )
        }
    }

    private func stepButton(
        symbol: String,
        enabled: Bool,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(enabled ? palette.ink : palette.mutedInk.opacity(0.35))
                .frame(
                    width: EditorialLayout.controlHitTarget,
                    height: EditorialLayout.controlHitTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

struct EditorialSheetModifier: ViewModifier {
    let palette: EditorialPalette
    let detents: Set<PresentationDetent>

    func body(content: Content) -> some View {
        content
            .presentationBackground(palette.background)
            .presentationCornerRadius(EditorialLayout.sheetCornerRadius)
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
    }
}

extension View {
    func editorialSheet(
        palette: EditorialPalette,
        detents: Set<PresentationDetent> = [.large]
    ) -> some View {
        modifier(EditorialSheetModifier(palette: palette, detents: detents))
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
    /// Optional tint for the end-cap dot (e.g. today's recovery tone); defaults to the line color.
    var endDotColor: Color? = nil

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
                            .fill(endDotColor ?? color)
                            .frame(width: 4.5, height: 4.5)
                            .position(last)
                    }
                }
            } else if values.count == 1 {
                Circle()
                    .fill(endDotColor ?? color)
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

/// Minimal top status bar: strap battery/link state on the left, settings on the right.
struct EditorialTopBar: View {
    @Environment(\.editorialPalette) private var palette
    let deviceLabel: String
    let batteryText: String?
    let statusText: String
    let isConnected: Bool
    let isSyncing: Bool
    let isDemoMode: Bool
    let onSync: () -> Void
    let onOpenDevices: () -> Void
    let onOpenLive: () -> Void
    let onOpenSettings: () -> Void
    let onSwitchToClassic: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if isDemoMode {
                Button(action: onOpenSettings) {
                    Text("DEMO")
                        .font(EditorialType.scaleMono.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay {
                            Rectangle().stroke(palette.amber, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Demo mode active. Tap to open Settings.")
            }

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

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(palette.ink)
                    .frame(
                        width: EditorialLayout.controlHitTarget,
                        height: EditorialLayout.controlHitTarget
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 4)
        .overlay(alignment: .bottom) { EditorialRule() }
    }
}

/// Editorial-styled suggestion card for an auto-detected sustained-elevated-HR workout window.
struct EditorialDetectedWorkoutCard: View {
    @Environment(\.editorialPalette) private var palette
    let candidate: DetectedWorkout
    let isSaving: Bool
    let onPickSport: () -> Void
    let onQuickSave: () -> Void
    let onDismiss: () -> Void

    private static let mediumDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale.current
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    private var windowSummary: String {
        let startDate = Date(timeIntervalSince1970: TimeInterval(candidate.startSec))
        let endDate = Date(timeIntervalSince1970: TimeInterval(candidate.endSec))
        let start = EditorialSleepFormat.timeFormatter.string(from: startDate)
        let end = EditorialSleepFormat.timeFormatter.string(from: endDate)
        let cal = Calendar.current
        let dayPrefix: String
        if cal.isDateInToday(startDate) {
            dayPrefix = "Today"
        } else if cal.isDateInYesterday(startDate) {
            dayPrefix = "Yesterday"
        } else {
            dayPrefix = Self.mediumDateFormatter.string(from: startDate)
        }
        return "Elevated heart rate · \(dayPrefix) \(start)–\(end)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(palette.amber)
                .frame(width: 2.5)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center) {
                    EditorialKicker(text: "Detected workout", color: palette.amber)
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.mutedInk)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)
                    .accessibilityLabel("Dismiss detected workout suggestion")
                }

                Text(windowSummary)
                    .font(EditorialType.sleepVerdict)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("\(candidate.durationMin)m · avg \(candidate.avgBpm) bpm · peak \(candidate.peakBpm) bpm")
                    .font(EditorialType.scaleMono)
                    .monospacedDigit()
                    .foregroundStyle(palette.mutedInk)

                HStack(spacing: 8) {
                    Button(action: onPickSport) {
                        Text("PICK SPORT & SAVE")
                            .font(EditorialType.micro.weight(.semibold))
                            .tracking(0.6)
                            .foregroundStyle(palette.background)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 36)
                            .background(palette.sage)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)

                    Button(action: onQuickSave) {
                        Text("QUICK SAVE")
                            .font(EditorialType.micro.weight(.medium))
                            .tracking(0.6)
                            .foregroundStyle(palette.ink)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 36)
                            .background(palette.background)
                            .overlay {
                                Rectangle().stroke(palette.rule, lineWidth: 1)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)
                }
                .padding(.top, 2)
            }
            .padding(13)
        }
        .background(palette.paper)
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 12)
    }
}

/// Compact entry point for the reversible detected workout review sheet.
struct EditorialDetectedWorkoutEntry: View {
    @Environment(\.editorialPalette) private var palette
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "figure.run")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(palette.amber)
                    .frame(width: 34, height: 34)
                    .background(palette.background)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Detected workouts")
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    EditorialKicker(
                        text: "\(count) session\(count == 1 ? "" : "s") · ready to review",
                        color: palette.amber
                    )
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(11)
            .background(palette.paper)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Review \(count) detected workout sessions")
        .accessibilityHint("Opens workout inclusion review")
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 11)
    }
}

/// Batch include/exclude editor for detected sessions. Excluded detections are persisted by the store
/// and remain in this list so they can be included in a later review.
struct EditorialDetectedWorkoutReviewSheet: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let items: [EditorialDetectedWorkoutReview]
    let onApply: ([EditorialDetectedWorkoutReview]) async -> Bool

    @State private var draftIncluded: [String: Bool]
    @State private var isApplying = false
    @State private var failure = false

    init(items: [EditorialDetectedWorkoutReview],
         onApply: @escaping ([EditorialDetectedWorkoutReview]) async -> Bool) {
        self.items = items
        self.onApply = onApply
        _draftIncluded = State(initialValue: Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.isIncluded) }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EditorialKicker(text: "Workout detection", color: palette.amber)
                Text("Review sessions")
                    .font(EditorialType.screenTitle)
                    .foregroundStyle(palette.ink)
                    .padding(.top, 5)
                Text("Include detected sessions you want saved to Activity. Turn one off to keep it here for later.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)

                HStack(alignment: .firstTextBaseline) {
                    EditorialKicker(text: "Selected")
                    Spacer()
                    Text(inclusionSummary)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
                .padding(.top, 18)
                EditorialRule().padding(.top, 9)

                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { EditorialRule() }
                    workoutRow(item)
                }

                Text("Sessions marked not included stay in this review and can be included again.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, EditorialLayout.sheetTopInset)
            .padding(.bottom, EditorialLayout.sheetBottomInset)
        }
        .background(palette.background)
        .onChange(of: items) { _, updated in
            draftIncluded = Dictionary(uniqueKeysWithValues: updated.map { ($0.id, $0.isIncluded) })
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: applyChanges) {
                HStack(spacing: 8) {
                    if isApplying { ProgressView().tint(palette.background) }
                    Text("Apply changes")
                        .font(EditorialType.body.weight(.medium))
                }
                .frame(maxWidth: .infinity, minHeight: EditorialLayout.controlHitTarget)
                .foregroundStyle(canApply ? palette.background : palette.mutedInk)
                .background(canApply ? palette.sage : palette.paper)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isApplying || !canApply)
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(palette.background)
        }
        .alert("Couldn’t apply workout changes", isPresented: $failure) {
            Button("OK", role: .cancel) {}
        }
    }

    private func workoutRow(_ item: EditorialDetectedWorkoutReview) -> some View {
        let included = draftIncluded[item.id, default: item.isIncluded]
        let startDate = Date(timeIntervalSince1970: TimeInterval(item.startSec))
        let endDate = Date(timeIntervalSince1970: TimeInterval(item.endSec))
        let dayLabel: String = {
            if Calendar.current.isDateInToday(startDate) { return "Today" }
            if Calendar.current.isDateInYesterday(startDate) { return "Yesterday" }
            return EditorialSleepFormat.upperDateFormatter.string(from: startDate)
        }()
        let interval = "\(dayLabel) · \(EditorialSleepFormat.timeFormatter.string(from: startDate))–\(EditorialSleepFormat.timeFormatter.string(from: endDate))"

        return VStack(alignment: .leading, spacing: 8) {
            Text(interval)
                .font(EditorialType.sleepBody)
                .foregroundStyle(included ? palette.ink : palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(item.durationMin)m · avg \(item.avgBpm) bpm · peak \(item.peakBpm) bpm")
                .font(EditorialType.scaleMono)
                .monospacedDigit()
                .foregroundStyle(palette.mutedInk)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(included ? "Included" : "Not included")
                        .font(EditorialType.caption.weight(.medium))
                        .foregroundStyle(included ? palette.sage : palette.mutedInk)
                    Text("Include in activity")
                        .font(EditorialType.micro)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer()
                Toggle("Include in activity", isOn: Binding(
                    get: { draftIncluded[item.id, default: item.isIncluded] },
                    set: { draftIncluded[item.id] = $0 }
                ))
                .labelsHidden()
                .tint(palette.sage)
                .accessibilityLabel("Include in activity · \(interval)")
                .accessibilityValue(included ? "Included" : "Not included")
            }
            .frame(minHeight: EditorialLayout.controlHitTarget)
        }
        .padding(.vertical, 13)
    }

    private var includedCount: Int {
        items.filter { draftIncluded[$0.id, default: $0.isIncluded] }.count
    }

    private var inclusionSummary: String {
        "\(includedCount) included · \(items.count - includedCount) not included"
    }

    private var canApply: Bool {
        items.contains { draftIncluded[$0.id, default: $0.isIncluded] != $0.isIncluded } || includedCount > 0
    }

    private func applyChanges() {
        guard !isApplying, canApply else { return }
        isApplying = true
        Task {
            let updated = items.map { item in
                EditorialDetectedWorkoutReview(
                    candidate: item.candidate,
                    isIncluded: draftIncluded[item.id, default: item.isIncluded]
                )
            }
            let applied = await onApply(updated)
            isApplying = false
            if applied { dismiss() } else { failure = true }
        }
    }
}
#endif
