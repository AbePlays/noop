#if os(iOS)
import SwiftUI

/// Tab 2 — Body.
/// Groups signals by system and keeps their meaning, direction, and personal-history context visible.
struct BodyBaselineView: View {
    @Environment(\.editorialPalette) private var palette
    @EnvironmentObject private var live: LiveState
    @State private var selectedWindow: EditorialWindow = .d14

    let summary: DaySummary?
    let baselinesProvider: (EditorialWindow) -> [PersonalBaseline]
    let vo2Max: EditorialVo2MaxSummary?
    @Binding var expandedSignal: SignalKey?
    let onOpenLive: () -> Void
    let onRefresh: () async -> Void

    private var baselines: [PersonalBaseline] {
        baselinesProvider(selectedWindow)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                liveHeartRateEntry
                EditorialRule()
                signalGroup(
                    title: "Heart & recovery",
                    note: "PERSONAL SIGNALS",
                    keys: [.hrv, .rhr]
                )
                EditorialRule()
                vo2MaxCard
                EditorialRule()
                signalGroup(
                    title: "Overnight physiology",
                    note: "SLEEP-BASED",
                    keys: [.respRate, .skinTemp, .sleepDuration]
                )
            }
        }
        .background(palette.background)
        .refreshable {
            await onRefresh()
        }
    }

    private var liveHeartRateEntry: some View {
        Button(action: onOpenLive) {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(live.connected && live.heartRate != nil ? palette.sage : palette.mutedInk)
                    .frame(width: 34, height: 34)
                    .background(palette.background)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Live heart rate")
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    EditorialKicker(text: liveHeartRateStatus)
                }

                Spacer(minLength: 4)

                if live.connected, let heartRate = live.heartRate {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(heartRate)")
                            .font(EditorialType.dataMono)
                            .monospacedDigit()
                        Text("bpm")
                            .font(EditorialType.scaleMono)
                    }
                    .foregroundStyle(palette.ink)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(11)
            .background(palette.paper)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Live heart rate, \(liveHeartRateStatus)")
        .accessibilityHint("Opens the live heart-rate console")
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 11)
    }

    private var liveHeartRateStatus: String {
        guard live.connected else { return "DEVICE OFFLINE · OPEN CONSOLE" }
        guard live.heartRate != nil else { return "CONNECTED · WAITING FOR READING" }
        return "LIVE · RECEIVING"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorialKicker(text: "Your body · \(selectedWindow.rawValue)-day view")
            Text("Signals, in their own context.")
                .font(EditorialType.verdict)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("What each measure reflects, how to read its direction, and how it compares with your recent history.")
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(2)
            if let summary {
                Text("For \(summary.shortDateLabel)")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
            }

            HStack(spacing: 6) {
                Text("COMPARE")
                    .font(EditorialType.scaleMono)
                    .tracking(0.5)
                    .foregroundStyle(palette.mutedInk)
                Spacer()
                ForEach(EditorialWindow.allCases) { window in
                    Button {
                        selectedWindow = window
                    } label: {
                        Text(window.label)
                            .font(EditorialType.scaleMono.weight(.medium))
                            .foregroundStyle(selectedWindow == window ? palette.sage : palette.mutedInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(selectedWindow == window ? palette.sage.opacity(0.08) : .clear)
                            .overlay {
                                Rectangle()
                                    .stroke(selectedWindow == window ? palette.sage : palette.rule, lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Compare over \(window.rawValue) days")
                    .accessibilityAddTraits(selectedWindow == window ? .isSelected : [])
                }
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 18)
    }

    private func signalGroup(title: String, note: String, keys: [SignalKey]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                EditorialKicker(text: title)
                Spacer()
                EditorialKicker(text: note)
            }
            .padding(.bottom, 4)

            ForEach(keys) { key in
                signalRow(key)
                if key != keys.last {
                    EditorialRule()
                        .opacity(0.7)
                }
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 13)
    }

    private func signalRow(_ key: SignalKey) -> some View {
        let baseline = baselines.first(where: { $0.key == key })
        let isOpen = expandedSignal == key

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                expandedSignal = isOpen ? nil : key
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(key.title)
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 4)
                    Text(baseline?.formattedCurrent ?? "—")
                        .font(EditorialType.dataMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(palette.mutedInk)
                }

                Text(key.bodyMeaning)
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)

                Text(key.bodyDirection)
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .center, spacing: 8) {
                    Text(rangeStatus(for: baseline))
                        .font(EditorialType.scaleMono)
                        .foregroundStyle(palette.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if let baseline, baseline.history.count >= 2 {
                        EditorialSparkline(
                            values: baseline.history,
                            color: palette.sage,
                            lineWidth: 1.3,
                            showEndDot: true
                        )
                        .frame(width: 62, height: 22)
                    }
                }
                .padding(.top, 2)

                if isOpen {
                    expandedSignalDetail(key: key, baseline: baseline)
                        .padding(.top, 5)
                        .transition(.opacity)
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(key.title), \(baseline?.formattedCurrent ?? "no reading")"))
        .accessibilityValue(Text("\(key.bodyMeaning) \(key.bodyDirection)"))
        .accessibilityHint("Shows this signal's personal history and range")
    }

    @ViewBuilder
    private func expandedSignalDetail(key: SignalKey, baseline: PersonalBaseline?) -> some View {
        EditorialRule()
            .opacity(0.65)

        if let baseline {
            VStack(alignment: .leading, spacing: 8) {
                if baseline.history.count >= 2 {
                    EditorialSparkline(
                        values: baseline.history,
                        color: palette.sage,
                        lineWidth: 1.5
                    )
                    .frame(height: 40)
                    .accessibilityLabel("\(key.title) trend over the last \(selectedWindow.rawValue) days")
                }

                if baseline.sampleCount >= EditorialTodayNarrative.calibratingSampleThreshold {
                    EditorialRangeBandBar(baseline: baseline, accentColor: palette.ink)
                    HStack {
                        Text(baseline.axisMinLabel)
                        Spacer()
                        Text(baseline.normalBandLabel)
                        Spacer()
                        Text(baseline.axisMaxLabel)
                    }
                    .font(EditorialType.scaleMono)
                    .monospacedDigit()
                    .foregroundStyle(palette.mutedInk)
                } else {
                    Text("Your personal range is still building from \(baseline.sampleCount) readings.")
                        .font(EditorialType.scaleMono)
                        .foregroundStyle(palette.mutedInk)
                }

                Text("Middle 50% of readings in this \(selectedWindow.rawValue)-day window.")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.top, 7)
        } else {
            Text("Waiting for readings. Your personal trend and range will appear here as data arrives.")
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(2)
                .padding(.top, 7)
        }
    }

    private var vo2MaxCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                EditorialKicker(text: "Aerobic fitness")
                Spacer()
                EditorialKicker(text: "Slower-moving")
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(vo2Max?.formattedValue ?? "Estimated VO₂ max")
                    .font(vo2Max == nil ? EditorialType.rowTitle : .system(size: 31, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                if vo2Max != nil {
                    Text("mL/kg/min")
                        .font(EditorialType.vitalUnit)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer()
                if let delta = vo2Max?.deltaText {
                    Text(delta)
                        .font(EditorialType.scaleMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.mutedInk)
                }
            }

            Text("Estimate of aerobic capacity—not a lab measurement.")
                .font(EditorialType.scaleMono)
                .foregroundStyle(palette.mutedInk)
            Text("Higher generally reflects greater aerobic capacity.")
                .font(EditorialType.scaleMono)
                .foregroundStyle(palette.mutedInk)

            if let vo2Max {
                if vo2Max.history.count >= 2 {
                    EditorialSparkline(values: vo2Max.history, color: palette.sage, lineWidth: 1.4)
                        .frame(height: 30)
                }
                Text(vo2Max.methodLabel)
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
            } else {
                Text("Being evaluated")
                    .font(EditorialType.caption.weight(.medium))
                    .foregroundStyle(palette.ink)
                    .padding(.top, 2)
                Text("Needs age and sex in your profile, plus resting-heart-rate data from at least 4 of the last 7 nights.")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 13)
    }

    private func rangeStatus(for baseline: PersonalBaseline?) -> String {
        guard let baseline else { return "Waiting for readings · personal range will build" }
        guard baseline.currentValue != nil else {
            return "No latest reading · \(baseline.sampleCount) recent readings"
        }
        guard baseline.sampleCount >= EditorialTodayNarrative.calibratingSampleThreshold else {
            return "Building personal range · \(baseline.sampleCount) readings"
        }
        if baseline.isBelowBand { return "Below your usual band · \(baseline.normalBandLabel)" }
        if baseline.isAboveBand { return "Above your usual band · \(baseline.normalBandLabel)" }
        return "Within your usual band · \(baseline.normalBandLabel)"
    }
}
#endif
