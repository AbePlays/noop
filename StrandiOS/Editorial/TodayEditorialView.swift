#if os(iOS)
import SwiftUI
import StrandAnalytics

/// Tab 1 — Daylight Monograph.
/// Insight-first hierarchy: hero, what moved, sleep, plan, pattern, and the day's next action.
struct TodayEditorialView: View {
    @Environment(\.editorialPalette) private var palette
    @State private var activeMetric: TodayMetricInfo?
    let summary: DaySummary?
    let baselines: [PersonalBaseline]
    let sleepDebt: EditorialSleepDebtSummary?
    let dailyPlan: EditorialDailyPlan?
    let behaviorInsight: EditorialBehaviorInsight?
    let digest: EditorialTodayDigest
    let detectedWorkout: DetectedWorkout?
    let isSavingDetected: Bool
    let canStepBack: Bool
    let canStepForward: Bool
    let onStepDay: (Int) -> Void
    let onJumpToBand: (SignalKey) -> Void
    let onOpenActivity: () -> Void
    let onOpenLog: () -> Void
    let onOpenArchive: () -> Void
    let onOpenSleep: () -> Void
    let onOpenCheckIn: (String?) -> Void
    let onPickSportDetected: (DetectedWorkout) -> Void
    let onQuickSaveDetected: (DetectedWorkout) async -> Void
    let onDismissDetected: (DetectedWorkout) -> Void
    let onRefresh: () async -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let summary {
                    heroSection(summary)
                    EditorialRule()
                    if let candidate = detectedWorkout {
                        EditorialDetectedWorkoutCard(
                            candidate: candidate,
                            isSaving: isSavingDetected,
                            onPickSport: { onPickSportDetected(candidate) },
                            onQuickSave: { Task { await onQuickSaveDetected(candidate) } },
                            onDismiss: { onDismissDetected(candidate) }
                        )
                        EditorialRule()
                    }
                    movedSection(digest.moved)
                    EditorialRule()
                    sleepSection(summary)
                    EditorialRule()
                    stepsSection
                    EditorialRule()
                    if let dailyPlan { dailyPlanSection(dailyPlan, digest.strain) }
                    if let behaviorInsight {
                        behaviorInsightSection(behaviorInsight)
                        EditorialRule()
                    } else if let calibration = digest.calibration {
                        patternCalibrationSection(calibration)
                        EditorialRule()
                    }
                    checkInSection(digest.checkIn)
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
        .sheet(item: $activeMetric) { metric in
            TodayMetricSheet(
                metric: metric,
                summary: summary,
                baselines: baselines,
                sleepDebt: sleepDebt,
                onOpenBand: { key in
                    activeMetric = nil
                    onJumpToBand(key)
                },
                onOpenActivity: {
                    activeMetric = nil
                    onOpenActivity()
                },
                onOpenArchive: {
                    activeMetric = nil
                    onOpenArchive()
                },
                onOpenSleep: {
                    activeMetric = nil
                    onOpenSleep()
                }
            )
            .environment(\.editorialPalette, palette)
            .editorialSheet(palette: palette, detents: [.medium, .large])
        }
    }

    // MARK: - Sections

    private func heroSection(_ s: DaySummary) -> some View {
        let tone = recoveryTone(s.recoveryPct)
        let accent = palette.color(for: tone)

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    EditorialKicker(text: "\(s.shortDateLabel) · Recovery Index")
                    Button {
                        activeMetric = .recovery
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Explain Recovery Index")
                }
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

            if let why = digest.why {
                EditorialRule()
                    .padding(.top, 14)
                VStack(alignment: .leading, spacing: 4) {
                    EditorialKicker(text: why.kicker)
                    HStack(alignment: .top, spacing: 0) {
                        whyText(why)
                    }
                }
                .padding(.top, 9)
            }

            if !digest.recoverySeries.isEmpty {
                recoverySparkline(digest.recoverySeries)
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.pageTopInset)
    }

    private var dayStepper: some View {
        EditorialDateStepper(
            canStepBack: canStepBack,
            canStepForward: canStepForward,
            previousLabel: "Previous day",
            nextLabel: "Next day",
            onStepBack: { onStepDay(-1) },
            onStepForward: { onStepDay(1) }
        )
    }

    private func whyText(_ why: EditorialRecoveryWhy) -> some View {
        why.segments.reduce(Text("")) { result, segment in
            if let tone = segment.tone {
                result + Text("■ ").foregroundColor(palette.color(for: tone)) +
                    Text(segment.text).foregroundColor(palette.mutedInk)
            } else {
                result + Text(segment.text).foregroundColor(palette.mutedInk)
            }
        }
        .font(EditorialType.caption)
        .lineSpacing(2.5)
    }

    private func recoverySparkline(_ values: [Double]) -> some View {
        let minValue = values.min() ?? 0
        let maxValue = values.max() ?? 100
        let range = max(1, maxValue - minValue)
        return GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                Rectangle()
                    .fill(palette.rule)
                    .frame(height: 1)
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                        let height = 3 + ((value - minValue) / range) * 12
                        Rectangle()
                            .fill(index == values.count - 1 ? palette.sage : palette.mutedInk.opacity(0.35))
                            .frame(width: 8, height: height)
                    }
                }
            }
            .frame(width: proxy.size.width, alignment: .leading)
        }
        .frame(height: 16)
    }

    private func movedSection(_ moved: TodayMovedSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorialSectionHeading(
                title: "What moved",
                detail: "vs 14d normal",
                bottomInset: EditorialLayout.sectionHeadingGap
            )

            if moved.rows.isEmpty, let calibrating = moved.calibratingText {
                Text(calibrating)
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.top, 12)
            }

            ForEach(moved.rows) { row in
                Button {
                    activeMetric = TodayMetricInfo(rawValue: row.key.rawValue)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Rectangle()
                            .fill(palette.color(for: row.tone))
                            .frame(width: 5, height: 5)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(row.label) \(row.valueText)")
                                .font(.system(size: 15, weight: .semibold, design: .serif))
                                .foregroundStyle(palette.ink)
                            Text(row.statusText)
                                .font(EditorialType.caption)
                                .foregroundStyle(palette.mutedInk)
                        }
                        Spacer()
                        Image(systemName: "info.circle")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.mutedInk)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if let inRange = moved.inRangeText {
                Button {
                    if let first = moved.rows.first?.key {
                        onJumpToBand(first)
                    } else if let key = baselines.first(where: { $0.isBelowBand == false && $0.isAboveBand == false })?.key {
                        onJumpToBand(key)
                    }
                } label: {
                    HStack {
                        Text(inRange)
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.mutedInk)
                        Spacer()
                        Text("VIEW BODY →")
                            .font(EditorialType.micro)
                            .foregroundStyle(palette.ink)
                    }
                    .padding(.top, moved.rows.isEmpty ? 12 : 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func vitalsGrid(_ s: DaySummary) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                vitalCell(
                    key: .hrv,
                    label: SignalKey.hrv.shortLabel,
                    reading: s.signals[.hrv],
                    unit: "ms"
                )
                EditorialVerticalRule()
                vitalCell(
                    key: .rhr,
                    label: SignalKey.rhr.shortLabel,
                    reading: s.signals[.rhr],
                    unit: "bpm"
                )
            }
            EditorialRule()
            HStack(spacing: 0) {
                vitalCell(
                    key: .strain,
                    label: SignalKey.strain.shortLabel,
                    reading: s.signals[.strain],
                    unit: "",
                    fallbackSub: "of \(s.strainScaleMax)"
                )
                EditorialVerticalRule()
                vitalCell(
                    key: .respRate,
                    label: SignalKey.respRate.shortLabel,
                    reading: s.signals[.respRate],
                    unit: "/m"
                )
            }
            EditorialRule()
            HStack(spacing: 0) {
                vitalCell(
                    key: .skinTemp,
                    label: SignalKey.skinTemp.shortLabel,
                    reading: s.signals[.skinTemp],
                    unit: "°C",
                    fallbackSub: "vs personal range"
                )
                EditorialVerticalRule()
                sleepDebtCell(sleepDebt)
            }
        }
    }

    private func vitalCell(
        key: TodayMetricInfo,
        label: String,
        reading: SignalReading?,
        unit: String,
        fallbackSub: String = "—"
    ) -> some View {
        Button {
            activeMetric = key
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    EditorialKicker(text: label)
                    Image(systemName: "info.circle")
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(palette.mutedInk.opacity(0.8))
                }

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
            .padding(.vertical, EditorialLayout.sectionVerticalInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(
            [label, reading?.formattedValue, unit.isEmpty ? nil : unit]
                .compactMap { $0 }
                .joined(separator: " ")
        ))
        .accessibilityHint("Opens an explanation of this measurement")
    }

    private func sleepDebtCell(_ debt: EditorialSleepDebtSummary?) -> some View {
        Button {
            activeMetric = .sleepDebt
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    EditorialKicker(text: "Sleep Debt")
                    Image(systemName: "info.circle")
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(palette.mutedInk.opacity(0.8))
                }

                Text(debt.map { $0.isInDebt ? "≈\($0.headline)" : "On target" } ?? "—")
                    .font(EditorialType.vitalValue)
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)

                Text(debt.map {
                    String(localized: "\($0.nightCount)-night estimate")
                } ?? "Builds as sleep syncs")
                    .font(EditorialType.deltaMono)
                    .foregroundStyle(palette.mutedInk)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, EditorialLayout.sectionVerticalInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Explain sleep debt")
        .accessibilityHint("Shows the recent sleep shortfall estimate")
    }

    private func sleepSection(_ s: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button(action: onOpenSleep) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(s.sleep.map { "Sleep · \($0.totalLabel)" } ?? "Sleep")
                            .font(.system(size: 13.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                        Spacer()
                        if let napText = digest.napText {
                            Text(napText)
                                .font(EditorialType.scaleMono)
                                .foregroundStyle(palette.amber)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .overlay(Rectangle().stroke(palette.amber, lineWidth: 1))
                        }
                        if let provenance = digest.sleepProvenance {
                            Text(provenance.chipText)
                                .font(EditorialType.scaleMono)
                                .foregroundStyle(palette.mutedInk)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .overlay(Rectangle().stroke(palette.rule, lineWidth: 1))
                        }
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
                .buttonStyle(.plain)
                .accessibilityHint("Opens the Sleep tab for this night")

                Button {
                    activeMetric = .sleep
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(palette.mutedInk)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Explain sleep measurements")
            }

            if let sleep = s.sleep {
                Button(action: onOpenSleep) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let comparison = digest.sleepComparison {
                            Text(comparison)
                                .font(EditorialType.caption)
                                .foregroundStyle(palette.mutedInk)
                        }
                        if let provenance = digest.sleepProvenance {
                            Text(provenance.detailText)
                                .font(EditorialType.scaleMono)
                                .foregroundStyle(palette.mutedInk)
                        }
                        EditorialStageBar(slices: sleep.timelineSlices, height: 11)

                        HStack(spacing: 12) {
                            stageLegendItem("Deep \(sleep.deepLabel)", color: palette.sage)
                            stageLegendItem("Core \(sleep.lightLabel)", color: palette.sageSoft)
                            stageLegendItem("REM \(sleep.remLabel)", color: palette.amber)
                            Spacer(minLength: 0)
                            stageLegendItem("Awake \(sleep.wakeLabel)", color: palette.track)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text("No sleep session recorded for this day yet.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func dailyPlanSection(_ plan: EditorialDailyPlan, _ strain: EditorialStrainProgress?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            EditorialSectionHeading(title: "Daily plan", detail: plan.status, detailColor: palette.sage)

            HStack(alignment: .firstTextBaseline) {
                Text(plan.headline)
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(palette.ink)
                Spacer()
                Text(plan.emphasis)
                    .font(EditorialType.verdict.italic())
                    .foregroundStyle(palette.sage)
            }

            if let recommendation = EditorialTodayNarrative.planRecommendation(
                strainCeiling: plan.strainCeiling,
                bedtimeLabel: plan.bedtimeLabel,
                sleepTargetMinutes: plan.sleepTargetMinutes
            ) {
                Text(recommendation)
                    .font(EditorialType.body)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(3)
            }

            if let strain {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("Strain today · \(strain.valueText)")
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.ink)
                        Spacer()
                        Text("of \(strain.ceilingText) ceiling")
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.mutedInk)
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(palette.track).frame(height: 4)
                            Rectangle()
                                .fill(strain.isNearCeiling ? palette.amber : palette.sage)
                                .frame(width: proxy.size.width * strain.fraction, height: 4)
                        }
                    }
                    .frame(height: 4)
                }
                .padding(.top, 2)
            }

            Text(plan.reason)
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(2.5)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func planCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            EditorialKicker(text: label)
            Text(value)
                .font(EditorialType.micro)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(palette.paper)
        .overlay {
            Rectangle().stroke(palette.rule, lineWidth: 1)
        }
    }

    private func behaviorInsightSection(_ insight: EditorialBehaviorInsight) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorialSectionHeading(
                title: "Building pattern",
                detail: insight.confidenceText,
                detailColor: palette.amber
            )

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(insight.behavior)
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.ink)
                    Text(insight.timingText)
                        .font(EditorialType.deltaMono)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(insight.deltaText)
                        .font(.system(size: 24, weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(palette.amber)
                    Text(insight.outcome)
                        .font(EditorialType.micro)
                        .foregroundStyle(palette.mutedInk)
                }
            }

            Text(insight.sentence)
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(2.5)
            Text(insight.sampleText)
                .font(EditorialType.deltaMono)
                .foregroundStyle(palette.mutedInk)
                .textCase(.uppercase)

            Button {
                onOpenCheckIn(insight.question)
            } label: {
                Text("LOG TONIGHT →")
                    .font(EditorialType.micro)
                    .foregroundStyle(palette.ink)
                    .padding(.top, 4)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(palette.sage).frame(height: 1)
                    }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func patternCalibrationSection(_ calibration: EditorialPatternCalibration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorialSectionHeading(
                title: calibration.title,
                detail: "Building evidence",
                detailColor: palette.amber
            )
            Text(calibration.sentence)
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(2.5)

            HStack(spacing: 5) {
                ForEach(0..<calibration.target, id: \.self) { index in
                    Rectangle()
                        .fill(index < calibration.completed ? palette.sage : palette.track)
                        .frame(width: 18, height: 4)
                }
                Spacer()
                Button {
                    onOpenCheckIn(nil)
                } label: {
                    Text("LOG TODAY →")
                        .font(EditorialType.micro)
                        .foregroundStyle(palette.ink)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func checkInSection(_ checkIn: EditorialCheckInDigest?) -> some View {
        Group {
            if let checkIn {
                VStack(alignment: .leading, spacing: 8) {
                    EditorialSectionHeading(
                        title: "Morning check-in",
                        detail: checkIn.statusText,
                        detailColor: checkIn.isAnswered ? palette.sage : palette.amber
                    )
                    Text(checkIn.noteText)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                    Button {
                        onOpenCheckIn(nil)
                    } label: {
                        HStack {
                            Text(checkIn.buttonTitle)
                                .font(EditorialType.body)
                                .foregroundStyle(palette.ink)
                            Spacer()
                            Text(checkIn.buttonMeta)
                                .font(EditorialType.micro)
                                .foregroundStyle(palette.ink)
                        }
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(palette.rule).frame(height: 1)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, EditorialLayout.horizontalInset)
                .padding(.vertical, EditorialLayout.sectionVerticalInset)
            }
        }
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
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                EditorialKicker(text: digest.activityKicker)
                Spacer()
                Button(action: onOpenLog) {
                    Text("OPEN LOG →")
                        .font(EditorialType.micro)
                        .tracking(0.5)
                        .foregroundStyle(palette.ink)
                }
                .buttonStyle(.plain)
            }
            HStack {
                Text(digest.activity.text)
                    .font(EditorialType.caption)
                    .foregroundStyle(digest.activity.isMuted ? palette.mutedInk : palette.ink)
                    .lineLimit(1)
                Spacer()
                if digest.activity.noteCount > 0 {
                    Text("\(digest.activity.noteCount) \(digest.activity.noteCount == 1 ? "note" : "notes")")
                        .font(EditorialType.deltaMono)
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 15)
    }

    private var stepsSection: some View {
        Button(action: onOpenActivity) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    EditorialKicker(text: "Steps")
                    if let steps = digest.steps {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(NumberFormatter.localizedString(from: NSNumber(value: steps.count), number: .decimal))
                                .font(.system(size: 30, weight: .regular, design: .serif))
                                .monospacedDigit()
                                .foregroundStyle(palette.ink)
                            Text(steps.isEstimated ? "est. steps" : "steps")
                                .font(EditorialType.caption)
                                .foregroundStyle(palette.mutedInk)
                        }
                    } else {
                        Text("No step count available")
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.mutedInk)
                            .padding(.top, 2)
                    }
                }
                Spacer()
                Image(systemName: "figure.walk")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(palette.sage)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.mutedInk.opacity(0.6))
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the Activity tab")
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

private enum TodayMetricInfo: String, Identifiable, Equatable {
    case recovery
    case hrv
    case rhr
    case strain
    case respRate
    case sleep
    case skinTemp
    case sleepDebt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recovery: return String(localized: "Recovery Index")
        case .hrv: return String(localized: "HRV · RMSSD")
        case .rhr: return String(localized: "Resting heart rate")
        case .strain: return String(localized: "Strain")
        case .respRate: return String(localized: "Respiratory rate")
        case .sleep: return String(localized: "Sleep")
        case .skinTemp: return String(localized: "Skin temperature change")
        case .sleepDebt: return String(localized: "Sleep Debt")
        }
    }

    var eyebrow: String {
        switch self {
        case .recovery: return String(localized: "DAILY SUMMARY · 0–100")
        case .hrv, .rhr: return String(localized: "BODY SIGNAL · OVERNIGHT")
        case .strain: return String(localized: "DAY LOAD")
        case .respRate: return String(localized: "BODY SIGNAL · SLEEP")
        case .sleep: return String(localized: "OVERNIGHT · STAGES ESTIMATED")
        case .skinTemp: return String(localized: "BODY SIGNAL · WRIST TEMPERATURE")
        case .sleepDebt: return String(localized: "SLEEP NEED · ROLLING 14-NIGHT ESTIMATE")
        }
    }

    var explanation: String {
        switch self {
        case .recovery:
            return String(localized: "A summary score from 0 to 100. Higher values mean stronger recovery according to this score. Use it as a guide alongside how you feel—not as a diagnosis or a training prescription.")
        case .hrv:
            return String(localized: "Heart-rate variability measures tiny changes in time between heartbeats, in milliseconds. Overnight values are most useful as a personal trend. The small change below the reading compares it with your recent average.")
        case .rhr:
            return String(localized: "The number of heartbeats per minute during a low-activity period of sleep. Compare it with your own usual level; the small change below the reading is versus your recent average.")
        case .strain:
            return String(localized: "A summary of cardiovascular load accumulated through the day from activity and elevated heart rate. The scale is nonlinear: a small increase near the top represents substantially more effort.")
        case .respRate:
            return String(localized: "Your average breaths per minute while asleep. It tends to stay fairly steady for each person, so a change from your own baseline is usually more useful than comparing with someone else. The small change below the reading is versus your recent average.")
        case .sleep:
            return String(localized: "Time asleep across Deep, Core (light), and REM stages. Stage estimates come from the strap and are not a clinical sleep study. Tap the sleep section to open the full night view.")
        case .skinTemp:
            return String(localized: "This is the change in wrist skin temperature from your recent baseline, not core body temperature. Many things can affect it; this value alone cannot identify illness.")
        case .sleepDebt:
            return String(localized: "An estimate of recent sleep shortfall, adjusted over a rolling 14-night window. Some of each shortfall carries forward; extra sleep above your base need does not create sleep credit. It is a planning estimate, not a medical measure.")
        }
    }

    var signalKey: SignalKey? {
        switch self {
        case .hrv: return .hrv
        case .rhr: return .rhr
        case .respRate: return .respRate
        case .sleep: return .sleepDuration
        case .skinTemp: return .skinTemp
        case .recovery, .strain: return nil
        case .sleepDebt: return nil
        }
    }

    var actionTitle: String {
        switch self {
        case .recovery: return String(localized: "EXPLORE BODY SIGNALS")
        case .hrv, .rhr, .respRate: return String(localized: "VIEW IN BODY")
        case .strain: return String(localized: "VIEW ACTIVITY")
        case .sleep: return String(localized: "OPEN SLEEP")
        case .skinTemp: return String(localized: "VIEW IN BODY")
        case .sleepDebt: return String(localized: "OPEN SLEEP")
        }
    }
}

private struct TodayMetricSheet: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let metric: TodayMetricInfo
    let summary: DaySummary?
    let baselines: [PersonalBaseline]
    let sleepDebt: EditorialSleepDebtSummary?
    let onOpenBand: (SignalKey) -> Void
    let onOpenActivity: () -> Void
    let onOpenArchive: () -> Void
    let onOpenSleep: () -> Void

    private var baseline: PersonalBaseline? {
        guard let key = metric.signalKey else { return nil }
        return baselines.first { $0.key == key }
    }

    private var reading: String? {
        switch metric {
        case .recovery:
            return summary?.recoveryPct.map { "\($0)%" }
        case .sleep:
            return summary?.sleep.map { "\($0.totalLabel) asleep" }
        case .hrv, .rhr, .strain, .respRate, .skinTemp:
            guard let key = readingSignalKey else { return nil }
            guard let value = summary?.signals[key]?.formattedValue else { return nil }
            let unit: String
            switch key {
            case .hrv: unit = " ms"
            case .rhr: unit = " bpm"
            case .respRate: unit = " breaths/min"
            case .strain: unit = " of \(summary?.strainScaleMax ?? "21")"
            case .skinTemp: unit = "°C"
            case .sleepDuration: unit = ""
            }
            return value + unit
        case .sleepDebt:
            guard let debt = sleepDebt else { return nil }
            return debt.isInDebt ? "≈\(debt.headline)" : String(localized: "On target")
        }
    }

    private var readingSignalKey: SignalKey? {
        if case .strain = metric { return .strain }
        return metric.signalKey
    }

    private var sleepEfficiencyText: String? {
        guard metric == .sleep, let efficiency = summary?.sleep?.efficiencyPct else { return nil }
        return String(localized: "Sleep efficiency: \(efficiency)% of time in bed was spent asleep.")
    }

    private var typicalText: String? {
        if let baseline {
            if baseline.sampleCount < 4 {
                let building = String(localized: "Personal range is still building · \(baseline.sampleCount) nights so far.")
                return [building, sleepEfficiencyText].compactMap { $0 }.joined(separator: " ")
            }
            let range = baseline.normalBandLabel.replacingOccurrences(of: "normal ", with: "")
            let unit: String
            switch baseline.key {
            case .hrv: unit = " ms"
            case .rhr: unit = " bpm"
            case .respRate: unit = " breaths/min"
            case .skinTemp: unit = "C"
            case .sleepDuration, .strain: unit = ""
            }
            let rangeText = String(localized: "Middle 50% of recent readings: \(range)\(unit) · \(baseline.sampleCount) days.")
            return [rangeText, sleepEfficiencyText].compactMap { $0 }.joined(separator: " ")
        }
        switch metric {
        case .recovery:
            let bands = String(localized: "In this app, 70+ is shown as strong, 45–69 as middle, and below 45 as low. These are display ranges, not medical thresholds.")
            guard summary?.recoveryDelta7d != nil else { return bands }
            return bands + " " + String(localized: "The arrow compares with your previous seven-day average.")
        case .strain:
            return String(localized: "Display scale: 0–\(summary?.strainScaleMax ?? "21"). Higher strain means more cardiovascular load.")
        case .sleep:
            return sleepEfficiencyText
        case .skinTemp:
            return String(localized: "This is a deviation from your wrist-temperature baseline. Its usual range is personal, and it is not a measure of core body temperature.")
        case .sleepDebt:
            guard let sleepDebt else {
                return String(localized: "Sleep history will populate this estimate after your strap syncs.")
            }
            return String(localized: "Estimate from \(sleepDebt.nightCount) nights, using a base need of \(EditorialSleepFormat.needLabel(sleepDebt.needMin)) per night. It carries part of recent shortfalls forward; it is not a medical measure.")
        case .hrv, .rhr, .respRate:
            return String(localized: "Your personal range is still building. Keep wearing and syncing your strap.")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EditorialKicker(text: metric.eyebrow)
                Text(metric.title)
                    .font(EditorialType.screenTitle)
                    .foregroundStyle(palette.ink)
                    .padding(.top, 5)

                if let reading {
                    Text(reading)
                        .font(EditorialType.dataMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.sage)
                        .padding(.top, 7)
                }

                Text(metric.explanation)
                    .font(EditorialType.body)
                    .lineSpacing(3)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                if let typicalText {
                    HStack(alignment: .top, spacing: 9) {
                        Rectangle()
                            .fill(palette.sage)
                            .frame(width: 2)
                        Text(typicalText)
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.top, 14)
                }

                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        switch metric {
                        case .recovery, .hrv: onOpenBand(.hrv)
                        case .rhr: onOpenBand(.rhr)
                        case .respRate: onOpenBand(.respRate)
                        case .skinTemp: onOpenBand(.skinTemp)
                        case .strain: onOpenActivity()
                        case .sleep, .sleepDebt: onOpenSleep()
                        }
                    }
                } label: {
                    Text(metric.actionTitle)
                        .font(EditorialType.micro.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(palette.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(palette.sage)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .padding(.top, 17)
            }
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, EditorialLayout.sheetTopInset)
            .padding(.bottom, EditorialLayout.sheetBottomInset)
        }
        .background(palette.background)
    }
}
#endif
