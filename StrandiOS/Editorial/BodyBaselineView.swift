#if os(iOS)
import SwiftUI

/// Tab 2 — Range Matrix.
/// Plots every signal directly against the user's rolling personal IQR band (no black-box scores).
/// Tapping a row expands its inline sparkline and plain-English physiological note.
struct BodyBaselineView: View {
    @Environment(\.editorialPalette) private var palette
    let summary: DaySummary?
    let baselines: [PersonalBaseline]
    @Binding var expandedSignal: SignalKey?
    let onRefresh: () async -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                EditorialRule()

                if baselines.isEmpty {
                    Text("Keep wearing your strap for a few nights to build personal baseline bands.")
                        .font(EditorialType.body)
                        .foregroundStyle(palette.mutedInk)
                        .padding(.horizontal, EditorialLayout.horizontalInset)
                        .padding(.vertical, 40)
                } else {
                    ForEach(baselines) { baseline in
                        baselineRow(baseline)
                        EditorialRule()
                    }
                }
            }
        }
        .background(palette.background)
        .refreshable {
            await onRefresh()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            EditorialKicker(text: "14-Day Personal Range · Tap any row")
            headlineText
                .padding(.top, 2)
            if let summary {
                Text("Comparing \(summary.shortDateLabel) against your rolling two-week interquartile range.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 20)
    }

    private var headlineText: some View {
        let shifted = baselines.filter { $0.isAboveBand || $0.isBelowBand }
        return Group {
            if let first = shifted.first {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(shifted.count == 1 ? "Shifted on" : "Moving on")
                        .font(EditorialType.verdict)
                        .foregroundStyle(palette.ink)
                    Text(first.key.shortLabel + ".")
                        .font(EditorialType.verdict.italic())
                        .foregroundStyle(markerColor(for: first))
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("Inside your")
                        .font(EditorialType.verdict)
                        .foregroundStyle(palette.ink)
                    Text("normal")
                        .font(EditorialType.verdict.italic())
                        .foregroundStyle(palette.sage)
                    Text("band.")
                        .font(EditorialType.verdict)
                        .foregroundStyle(palette.ink)
                }
            }
        }
    }

    private func baselineRow(_ b: PersonalBaseline) -> some View {
        let isOpen = expandedSignal == b.key
        let accent = markerColor(for: b)

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                expandedSignal = isOpen ? nil : b.key
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(b.key.title)
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Spacer()
                    Text(b.formattedCurrent)
                        .font(EditorialType.dataMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Text(b.zScoreLabel)
                        .font(EditorialType.micro)
                        .monospacedDigit()
                        .foregroundStyle(b.isAboveBand || b.isBelowBand ? accent : palette.mutedInk)
                        .padding(.leading, 4)
                }

                EditorialRangeBandBar(baseline: b, accentColor: accent)

                HStack {
                    Text(b.axisMinLabel)
                    Spacer()
                    Text(b.normalBandLabel)
                    Spacer()
                    Text(b.axisMaxLabel)
                }
                .font(EditorialType.scaleMono)
                .monospacedDigit()
                .foregroundStyle(palette.mutedInk)

                if isOpen {
                    VStack(alignment: .leading, spacing: 8) {
                        EditorialRule()
                            .opacity(0.65)
                            .padding(.top, 4)

                        if b.history.count >= 2 {
                            EditorialSparkline(values: b.history, color: accent, lineWidth: 1.5)
                                .frame(height: 36)
                        }

                        Text(b.key.explanation)
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.mutedInk)
                            .lineSpacing(3)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 15)
            .background(isOpen ? palette.paper : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func markerColor(for b: PersonalBaseline) -> Color {
        guard b.currentValue != nil else { return palette.mutedInk }
        if !b.isAboveBand && !b.isBelowBand { return palette.ink }

        switch b.key.higherIsBetter {
        case true?:
            return b.isAboveBand ? palette.sage : palette.hot
        case false?:
            return b.isBelowBand ? palette.sage : palette.hot
        case nil:
            return b.isAboveBand ? palette.hot : palette.ink
        }
    }
}
#endif
