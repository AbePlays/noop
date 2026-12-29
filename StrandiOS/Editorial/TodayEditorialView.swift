#if os(iOS)
import SwiftUI

/// Tab 1 — Daylight Monograph.
/// Calm editorial hierarchy: hero readiness figure + verdict, 2×2 hairline vitals grid,
/// proportional sleep bar, and a single doorway into the chronological day log.
struct TodayEditorialView: View {
    @Environment(\.editorialPalette) private var palette
    let summary: DaySummary?
    let eventCount: Int
    let canStepBack: Bool
    let canStepForward: Bool
    let onStepDay: (Int) -> Void
    let onJumpToBand: (SignalKey) -> Void
    let onOpenLog: () -> Void
    let onOpenArchive: () -> Void
    let onOpenSleep: () -> Void
    let onRefresh: () async -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let summary {
                    heroSection(summary)
                    EditorialRule()
                    vitalsGrid(summary)
                    EditorialRule()
                    sleepSection(summary)
                    EditorialRule()
                    footerRow(summary)
                } else {
                    emptyState
                }
            }
        }
        .background(palette.background)
        .refreshable {
            await onRefresh()
        }
    }

    // MARK: - Sections

    private func heroSection(_ s: DaySummary) -> some View {
        let tone = recoveryTone(s.recoveryPct)
        let accent = palette.color(for: tone)

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                EditorialKicker(text: "\(s.shortDateLabel) · Recovery Index")
                Spacer()
                dayStepper
            }

            HStack(alignment: .lastTextBaseline, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(s.recoveryPct.map { "\($0)" } ?? "—")
                        .font(EditorialType.heroNumber)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    if s.recoveryPct != nil {
                        Text("%")
                            .font(EditorialType.heroUnit)
                            .foregroundStyle(accent)
                    }
                }

                Spacer()

                if let delta = s.recoveryDelta7d {
                    let arrow = delta > 0 ? "↑" : (delta < 0 ? "↓" : "→")
                    let deltaColor: Color = delta > 0 ? palette.sage : (delta < 0 ? palette.hot : palette.mutedInk)
                    Text("\(arrow) \(abs(delta)) vs 7d")
                        .font(EditorialType.deltaMono)
                        .monospacedDigit()
                        .foregroundStyle(deltaColor)
                        .padding(.bottom, 3)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(deltaColor).frame(height: 1)
                        }
                }
            }
            .padding(.top, 8)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(s.verdictLead)
                    .font(EditorialType.verdict)
                    .foregroundStyle(palette.ink)
                Text(s.verdictEmphasis)
                    .font(EditorialType.verdict.italic())
                    .foregroundStyle(accent)
            }
            .padding(.top, 10)

            Text(s.brief)
                .font(EditorialType.body)
                .lineSpacing(3.5)
                .foregroundStyle(palette.mutedInk)
                .padding(.top, 7)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 22)
    }

    private var dayStepper: some View {
        HStack(spacing: 10) {
            Button { onStepDay(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(canStepBack ? palette.ink : palette.mutedInk.opacity(0.35))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canStepBack)
            .accessibilityLabel("Previous day")

            Button { onStepDay(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(canStepForward ? palette.ink : palette.mutedInk.opacity(0.35))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canStepForward)
            .accessibilityLabel("Next day")
        }
    }

    private func vitalsGrid(_ s: DaySummary) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                vitalCell(
                    label: SignalKey.hrv.shortLabel,
                    reading: s.signals[.hrv],
                    unit: "ms",
                    action: { onJumpToBand(.hrv) }
                )
                EditorialVerticalRule()
                vitalCell(
                    label: SignalKey.rhr.shortLabel,
                    reading: s.signals[.rhr],
                    unit: "bpm",
                    action: { onJumpToBand(.rhr) }
                )
            }
            EditorialRule()
            HStack(spacing: 0) {
                vitalCell(
                    label: SignalKey.strain.shortLabel,
                    reading: s.signals[.strain],
                    unit: "",
                    fallbackSub: "of \(s.strainScaleMax)",
                    action: onOpenArchive
                )
                EditorialVerticalRule()
                vitalCell(
                    label: SignalKey.respRate.shortLabel,
                    reading: s.signals[.respRate],
                    unit: "/m",
                    action: { onJumpToBand(.respRate) }
                )
            }
        }
    }

    private func vitalCell(
        label: String,
        reading: SignalReading?,
        unit: String,
        fallbackSub: String = "—",
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                EditorialKicker(text: label)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(reading?.formattedValue ?? "—")
                        .font(EditorialType.vitalValue)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    if reading != nil, !unit.isEmpty {
                        Text(unit)
                            .font(EditorialType.vitalUnit)
                            .foregroundStyle(palette.mutedInk)
                    }
                }

                Text(reading?.deltaText ?? fallbackSub)
                    .font(EditorialType.deltaMono)
                    .monospacedDigit()
                    .foregroundStyle(deltaColor(for: reading))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sleepSection(_ s: DaySummary) -> some View {
        Button(action: onOpenSleep) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(s.sleep.map { "Sleep · \($0.totalLabel)" } ?? "Sleep")
                        .font(.system(size: 13.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Spacer()
                    HStack(alignment: .center, spacing: 6) {
                        if let sleep = s.sleep {
                            let metaParts = [sleep.summaryRangeLabel, sleep.efficiencyPct.map { "\($0)%" }].compactMap { $0 }
                            if !metaParts.isEmpty {
                                Text(metaParts.joined(separator: " · "))
                                    .font(EditorialType.micro)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.mutedInk)
                            }
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.mutedInk.opacity(0.55))
                    }
                }

                if let sleep = s.sleep {
                    EditorialStageBar(slices: sleep.timelineSlices, height: 11)

                    HStack(spacing: 12) {
                        stageLegendItem("Deep \(sleep.deepLabel)", color: palette.sage)
                        stageLegendItem("Core \(sleep.lightLabel)", color: palette.sageSoft)
                        stageLegendItem("REM \(sleep.remLabel)", color: palette.amber)
                        Spacer(minLength: 0)
                        stageLegendItem("Awake \(sleep.wakeLabel)", color: palette.track)
                    }
                } else {
                    Text("No sleep session recorded for this day yet.")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the Sleep tab for this night")
    }

    private func stageLegendItem(_ text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(EditorialType.scaleMono)
                .monospacedDigit()
                .foregroundStyle(palette.mutedInk)
        }
    }

    private func footerRow(_ s: DaySummary) -> some View {
        HStack {
            Text(eventCount == 1 ? "1 timeline event" : "\(eventCount) timeline events")
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
            Spacer()
            Button(action: onOpenLog) {
                Text("OPEN LOG →")
                    .font(EditorialType.micro)
                    .tracking(0.5)
                    .foregroundStyle(palette.ink)
                    .padding(.bottom, 2)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(palette.sage).frame(height: 1)
                    }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 15)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            EditorialKicker(text: "No data yet")
            Text("Pair your WHOOP 4.0 and pull down to sync.")
                .font(EditorialType.verdict)
                .foregroundStyle(palette.ink)
            Text("Once your strap offloads overnight samples, your daily brief, personal baseline bands, and timeline will appear here.")
                .font(EditorialType.body)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(3)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 48)
    }

    // MARK: - Helpers

    private func recoveryTone(_ pct: Int?) -> EditorialSignalTone {
        guard let pct else { return .neutral }
        if pct >= 70 { return .good }
        if pct >= 45 { return .warn }
        return .low
    }

    private func deltaColor(for reading: SignalReading?) -> Color {
        guard let fav = reading?.isFavorable else { return palette.mutedInk }
        return fav ? palette.sage : palette.hot
    }
}
#endif
