#if os(iOS)
import SwiftUI
import StrandDesign

/// Tab 3 — Sleep.
///
/// A single night read like a page: masthead (total asleep + performance vs need + onset/wake/
/// efficiency), the real hypnogram (or an honest imported-totals box when the night has no
/// persisted timeline), the stage ledger against the 14-day typical, night vitals with 14-day
/// sparks, the 14-night debt ledger, and the 30-day total-sleep trend.
///
/// Every number arrives pre-derived in `EditorialSleepNight` (see `EditorialSleepBuilder`), which
/// threads upstream `SleepModel` / `Night` / `Stages`; this file only renders it.
struct EditorialSleepView: View {
    @Environment(\.editorialPalette) private var palette
    let nights: [EditorialSleepNight]
    let night: EditorialSleepNight?
    let canStepNewer: Bool
    let canStepOlder: Bool
    /// -1 steps to the newer night, +1 to the older night.
    let onStep: (Int) -> Void
    let onRefresh: () async -> Void
    let onMarkAwake: (EditorialSleepCorrection) async -> Bool
    let onUndoMarkAwake: () async -> Bool

    @State private var isCorrecting = false
    @State private var isCorrectionSheetPresented = false
    @State private var undoCorrectionLabel: String?
    @State private var correctionAlert: CorrectionAlert?

    private enum CorrectionAlert: String, Identifiable {
        case undoFailed

        var id: String { rawValue }
    }

    private static let stageRows: [(stage: SleepStage, label: String, carriesColor: Bool)] = [
        (.deep, "Deep", true),
        (.rem, "REM", true),
        (.light, "Light", false),
        (.awake, "Awake", false)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let night {
                    masthead(night)
                    if !corrections(for: night).isEmpty {
                        EditorialRule()
                        reviewSleepRecordButton(night)
                    }
                    if !night.naps.isEmpty {
                        EditorialRule()
                        sleepSplitSection(night)
                    }
                    EditorialRule()
                    hypnogramSection(night)
                    EditorialRule()
                    stageLedgerSection(night)
                    EditorialRule()
                    vitalsSection(night)
                    EditorialRule()
                    debtSection(night)
                    EditorialRule()
                    trendSection(night)
                } else {
                    emptyMasthead
                    EditorialRule()
                    emptyState
                }
            }
        }
        .background(palette.background)
        .onChange(of: night?.dayKey) { _, _ in
            isCorrectionSheetPresented = false
        }
        .refreshable {
            await onRefresh()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let undoCorrectionLabel {
                correctionUndoBanner(undoCorrectionLabel)
            }
        }
        .alert(item: $correctionAlert) { alert in
            switch alert {
            case .undoFailed:
                Alert(
                    title: Text("Couldn’t restore sleep entry"),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
        .sheet(isPresented: $isCorrectionSheetPresented) {
            if let night {
                let intervals = corrections(for: night)
                let compactSheetHeight = min(
                    620,
                    330 + CGFloat(intervals.count) * 90 + (undoCorrectionLabel == nil ? 0 : 48)
                )
                EditorialSleepCorrectionSheet(
                    nightLabel: night.upperDateLabel,
                    asleepLabel: night.hasStages
                        ? EditorialSleepFormat.hoursMinutes(night.asleepMin)
                        : "—",
                    intervals: intervals,
                    undoCorrectionLabel: undoCorrectionLabel,
                    onMarkAwake: markCorrectionAwake,
                    onUndoMarkAwake: performSleepUndo
                )
                .environment(\.editorialPalette, palette)
                .editorialSheet(
                    palette: palette,
                    detents: [.height(compactSheetHeight), .large]
                )
            }
        }
    }

    // MARK: - Masthead

    private func masthead(_ n: EditorialSleepNight) -> some View {
        let parts: (big: String, unit: String) = n.hasStages
            ? EditorialSleepFormat.asleepParts(n.asleepMin)
            : ("—", "asleep")

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                EditorialKicker(text: "Sleep · Night of \(n.upperDateLabel)")
                Spacer(minLength: 8)
                nightStepper
            }

            HStack(alignment: .bottom, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(parts.big)
                        .font(EditorialType.sleepHero)
                        .tracking(-1.4)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Text(parts.unit)
                        .font(EditorialType.sleepHeroUnit)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer(minLength: 8)
                perfBlock(n.performancePct, needMin: n.needMin)
            }
            .padding(.top, 14)

            metaRow([
                ("ONSET", n.onsetLabel),
                ("WAKE", n.wakeLabel),
                ("EFFICIENCY", n.efficiencyPct.map { "\($0)%" } ?? "—"),
                ("IN BED", n.inBedMin > 0 ? EditorialSleepFormat.hoursMinutes(n.inBedMin) : "—")
            ])
            .padding(.top, 10)

            verdictText(n.verdict)
                .padding(.top, 12)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.top, EditorialLayout.pageTopInset)
        .padding(.bottom, EditorialLayout.sectionVerticalInset)
    }

    private var emptyMasthead: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorialKicker(text: "Sleep · No nights yet")

            HStack(alignment: .bottom, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("—")
                        .font(EditorialType.sleepHero)
                        .tracking(-1.4)
                        .foregroundStyle(palette.ink)
                    Text("asleep")
                        .font(EditorialType.sleepHeroUnit)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer(minLength: 8)
                perfBlock(nil, needMin: 480)
            }
            .padding(.top, 14)

            metaRow([
                ("ONSET", "—"),
                ("WAKE", "—"),
                ("EFFICIENCY", "—")
            ])
            .padding(.top, 10)

            verdictText(EditorialSleepVerdict(lead: "No night to ", emphasis: "read", tail: " yet.", tone: .neutral))
                .padding(.top, 12)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.top, EditorialLayout.pageTopInset)
        .padding(.bottom, EditorialLayout.sectionVerticalInset)
    }

    private var nightStepper: some View {
        EditorialDateStepper(
            canStepBack: canStepOlder,
            canStepForward: canStepNewer,
            previousLabel: "Previous night",
            nextLabel: "Next night",
            onStepBack: { onStep(1) },
            onStepForward: { onStep(-1) }
        )
    }

    private func perfBlock(_ pct: Int?, needMin: Double) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(pct.map { "\($0)" } ?? "—")
                    .font(EditorialType.sleepPerf)
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                Text("%")
                    .font(EditorialType.sleepPerfUnit)
                    .foregroundStyle(palette.mutedInk)
            }
            EditorialKicker(text: "Of \(EditorialSleepFormat.needShort(needMin)) need")
        }
        .padding(.bottom, 2)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }

    private func metaRow(_ items: [(String, String)]) -> some View {
        HStack(spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(item.0.uppercased())
                        .font(EditorialType.kicker)
                        .tracking(0.85)
                        .foregroundStyle(palette.mutedInk)
                    Text(item.1)
                        .font(EditorialType.micro)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func verdictText(_ verdict: EditorialSleepVerdict) -> some View {
        (Text(verdict.lead)
            .font(EditorialType.sleepVerdict)
            .foregroundColor(palette.ink)
         + Text(verdict.emphasis)
            .font(EditorialType.sleepVerdict.italic())
            .foregroundColor(toneColor(verdict.tone))
         + Text(verdict.tail)
            .font(EditorialType.sleepVerdict)
            .foregroundColor(palette.ink))
            .lineSpacing(2.5)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(verdict.lead + verdict.emphasis + verdict.tail)
    }

    // MARK: - Sections

    private func sectionHeader(_ leading: String, _ trailing: String) -> some View {
        EditorialSectionHeading(
            title: leading,
            detail: trailing,
            bottomInset: EditorialLayout.sectionHeadingGap
        )
    }

    private func hypnogramSection(_ n: EditorialSleepNight) -> some View {
        let trailing: String
        if n.hasTimeline {
            trailing = "Stages approximate (on-device)"
        } else if n.hasStages {
            trailing = "Imported · totals only"
        } else {
            trailing = "No stages recorded"
        }

        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Hypnogram", trailing)

            if n.hasTimeline {
                EditorialSleepHypnogram(night: n)
                    .frame(height: EditorialSleepHypnogram.height)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sleep stage hypnogram")
                    .accessibilityValue(hypnogramAccessibilityValue(n))
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    // A stage-less night has no proportions to draw, so the box stands alone
                    // instead of a full-width neutral track that could be read as a stage.
                    if n.hasStages {
                        EditorialSleepStageBar(totals: n.stageTotals, height: 12)
                    }
                    unavailableTimelineBox(n)
                }
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func sleepSplitSection(_ n: EditorialSleepNight) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                sleepSplitCell("Main sleep", value: n.hasStages ? EditorialSleepFormat.hoursMinutes(n.asleepMin) : "—")
                sleepSplitCell("Nap(s)", value: n.napMin.map(EditorialSleepFormat.hoursMinutes) ?? "—")
                sleepSplitCell(
                    "Total",
                    value: n.hasStages
                        ? n.napMin.map { EditorialSleepFormat.hoursMinutes(n.asleepMin + $0) } ?? "—"
                        : "—"
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 13)

            if !n.naps.isEmpty {
                EditorialRule()
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(localized: "Nap details"))
                        .font(EditorialType.kicker)
                        .tracking(0.65)
                        .textCase(.uppercase)
                        .foregroundStyle(palette.mutedInk)
                        .padding(.bottom, 5)

                    ForEach(Array(n.naps.enumerated()), id: \.element.id) { index, nap in
                        if index > 0 {
                            EditorialRule()
                        }
                        napRow(nap, index: index)
                    }
                }
                .padding(.horizontal, EditorialLayout.horizontalInset)
                .padding(.top, 12)
                .padding(.bottom, 13)
            }
        }
    }

    private func reviewSleepRecordButton(_ night: EditorialSleepNight) -> some View {
        return Button {
            isCorrectionSheetPresented = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.sage)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Review sleep record")
                        .font(EditorialType.sleepBody.weight(.medium))
                        .foregroundStyle(palette.ink)
                    Text("Correct an interval recorded as sleep")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .accessibilityLabel(Text("Review sleep record"))
        .accessibilityHint(Text("Correct an interval recorded as sleep"))
    }

    private func corrections(for night: EditorialSleepNight) -> [EditorialSleepCorrection] {
        (night.mainCorrections + night.naps.compactMap(\.correction))
            .sorted { $0.startTs < $1.startTs }
    }

    private func markCorrectionAwake(_ correction: EditorialSleepCorrection) async -> Bool {
        guard !isCorrecting else { return false }
        isCorrecting = true
        let removed = await onMarkAwake(correction)
        isCorrecting = false
        if removed {
            undoCorrectionLabel = correction.label
        }
        return removed
    }

    private func performSleepUndo() async -> Bool {
        guard !isCorrecting else { return false }
        isCorrecting = true
        let restored = await onUndoMarkAwake()
        isCorrecting = false
        if restored {
            undoCorrectionLabel = nil
        }
        return restored
    }

    private func napRow(_ nap: EditorialSleepNap, index: Int) -> some View {
        let duration = nap.asleepMin.map(EditorialSleepFormat.hoursMinutes) ?? "—"
        let napLabel = "\(String(localized: "Nap")) \(index + 1)"

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    EditorialKicker(text: napLabel, color: palette.amber)
                    Text(nap.windowLabel)
                        .font(EditorialType.sleepBody)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(duration)
                        .font(EditorialType.sleepVitalValue)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Text(String(localized: "Asleep"))
                        .font(EditorialType.sleepVitalUnit)
                        .foregroundStyle(palette.mutedInk)
                }
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(napLabel)
        .accessibilityValue("\(duration) asleep, \(nap.windowLabel)")
    }

    private func correctionUndoBanner(_ label: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(palette.sage)
            Text("Marked awake · \(label)")
                .font(EditorialType.caption)
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button("Undo") {
                guard !isCorrecting else { return }
                Task {
                    if !(await performSleepUndo()) {
                        correctionAlert = .undoFailed
                    }
                }
            }
            .font(EditorialType.caption.weight(.medium))
            .foregroundStyle(palette.sage)
            .disabled(isCorrecting)
            .accessibilityLabel(Text("Undo sleep correction"))
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 10)
        .background(palette.paper)
        .overlay(alignment: .top) {
            EditorialRule()
        }
    }

    private func sleepSplitCell(_ label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(EditorialType.kicker)
                .tracking(0.65)
                .textCase(.uppercase)
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font(EditorialType.sleepVitalValue)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func unavailableTimelineBox(_ n: EditorialSleepNight) -> some View {
        let title = n.hasStages ? "Timeline unavailable for this night" : "No stage data for this night"
        let prefix = n.hasStages ? "IMPORTED TOTALS ONLY" : "STAGE-LESS NIGHT"
        let span = n.onsetLabel == n.wakeLabel ? n.onsetLabel : "\(n.onsetLabel) → \(n.wakeLabel)"

        return VStack(spacing: 4) {
            Text(title)
                .font(EditorialType.sleepImportedTitle)
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
            Text("\(prefix) · \(span)")
                .font(EditorialType.sleepImportedNote)
                .tracking(0.35)
                .foregroundStyle(palette.mutedInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .padding(.horizontal, 12)
        .background(palette.paper)
        .overlay { dashedBorder() }
        .accessibilityElement(children: .combine)
    }

    private func dashedBorder() -> some View {
        Rectangle()
            .strokeBorder(palette.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
    }

    private func hypnogramAccessibilityValue(_ n: EditorialSleepNight) -> String {
        let t = n.stageTotals
        return "Deep \(EditorialMath.formatDuration(minutes: t.deep)), "
            + "REM \(EditorialMath.formatDuration(minutes: t.rem)), "
            + "Light \(EditorialMath.formatDuration(minutes: t.light)), "
            + "Awake \(EditorialMath.formatDuration(minutes: t.awake))"
    }

    // MARK: Stage ledger

    private func stageLedgerSection(_ n: EditorialSleepNight) -> some View {
        let total = n.stageTotals.total

        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Stage ledger", n.typicalTotals == nil ? "Typical building" : "vs 14-day typical")

            HStack(spacing: 6) {
                Text("STAGE").frame(maxWidth: .infinity, alignment: .leading)
                Text("TIME").frame(width: 58, alignment: .trailing)
                Text("%").frame(width: 34, alignment: .trailing)
                Text("Δ TYP").frame(width: 62, alignment: .trailing)
            }
            .font(EditorialType.sleepTableHead)
            .tracking(0.55)
            .foregroundStyle(palette.mutedInk)
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(palette.strongRule)
                    .frame(height: EditorialLayout.strongRule)
            }

            ForEach(Array(Self.stageRows.enumerated()), id: \.offset) { idx, row in
                stageRow(
                    stage: row.stage,
                    label: row.label,
                    carriesColor: row.carriesColor,
                    totals: n.stageTotals,
                    typical: n.typicalTotals,
                    hasStages: n.hasStages,
                    total: total,
                    isLast: idx == Self.stageRows.count - 1
                )
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func stageRow(
        stage: SleepStage,
        label: String,
        carriesColor: Bool,
        totals: EditorialStageTotals,
        typical: EditorialStageTotals?,
        hasStages: Bool,
        total: Double,
        isLast: Bool
    ) -> some View {
        let mins = totals.minutes(for: stage)
        let typicalMins = typical?.minutes(for: stage)
        let diff: Double? = (hasStages && typicalMins != nil) ? mins - (typicalMins ?? 0) : nil
        let roundedDiff = diff.map { Int($0.rounded()) }

        let timeText = hasStages ? EditorialMath.formatDuration(minutes: mins) : "—"
        let pctText: String = {
            guard hasStages, total > 0 else { return "—" }
            return "\(Int((mins / total * 100).rounded()))%"
        }()
        let deltaText: String = {
            guard hasStages, let diff else { return "—" }
            return EditorialSleepFormat.deltaMinutes(diff)
        }()
        let deltaColor: Color = {
            guard carriesColor, let d = roundedDiff else { return palette.mutedInk }
            if d > 0 { return palette.sage }
            if d < 0 { return palette.hot }
            return palette.mutedInk
        }()

        return HStack(spacing: 6) {
            HStack(spacing: 7) {
                Circle()
                    .fill(stageColor(stage))
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(EditorialType.sleepVitalName)
                    .foregroundStyle(palette.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(timeText)
                .font(EditorialType.sleepTableTime)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .frame(width: 58, alignment: .trailing)

            Text(pctText)
                .font(EditorialType.sleepTableMeta)
                .monospacedDigit()
                .foregroundStyle(palette.mutedInk)
                .frame(width: 34, alignment: .trailing)

            Text(deltaText)
                .font(EditorialType.sleepTableMeta)
                .monospacedDigit()
                .foregroundStyle(deltaColor)
                .frame(width: 62, alignment: .trailing)
        }
        .padding(.top, 9)
        .padding(.bottom, isLast ? 1 : 9)
        .overlay(alignment: .bottom) {
            if !isLast {
                Rectangle()
                    .fill(palette.rule)
                    .frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Night vitals

    private func vitalsSection(_ n: EditorialSleepNight) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Night vitals", "14-day spark")

            ForEach(Array(n.vitals.enumerated()), id: \.element.id) { idx, vital in
                vitalRow(vital, isLast: idx == n.vitals.count - 1)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func vitalRow(_ vital: EditorialSleepVital, isLast: Bool) -> some View {
        let isMissing = vital.valueText == "—"
        let accent = vitalToneColor(vital.tone)

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(vital.name)
                    .font(EditorialType.sleepVitalName)
                    .foregroundStyle(palette.ink)
                Text(vital.deltaText)
                    .font(EditorialType.sleepVitalDelta)
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(vital.valueText)
                    .font(EditorialType.sleepVitalValue)
                    .monospacedDigit()
                    .foregroundStyle(isMissing ? palette.mutedInk : palette.ink)
                if !isMissing, !vital.unit.isEmpty {
                    Text(vital.unit)
                        .font(EditorialType.sleepVitalUnit)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Group {
                if vital.spark.count >= 2 {
                    EditorialSparkline(
                        values: vital.spark,
                        color: accent,
                        lineWidth: 1.35,
                        showEndDot: false
                    )
                } else {
                    Text("——")
                        .font(EditorialType.sleepVitalSparkMissing)
                        .tracking(0.9)
                        .foregroundStyle(palette.rule)
                }
            }
            .frame(width: 62, height: 22)
            .accessibilityHidden(true)
        }
        .padding(.top, 9)
        .padding(.bottom, isLast ? 1 : 9)
        .overlay(alignment: .bottom) {
            if !isLast {
                Rectangle()
                    .fill(palette.rule)
                    .frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Sleep debt

    private func debtSection(_ n: EditorialSleepNight) -> some View {
        let debt = n.debt

        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader("14-night sleep debt", "Need \(EditorialSleepFormat.hoursMinutes(debt.needMin))")

            HStack(alignment: .bottom, spacing: 12) {
                Text(debt.headline)
                    .font(EditorialType.sleepSectionBig)
                    .tracking(-0.5)
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Text("NET DEBT · 14-NIGHT WINDOW VS \(EditorialSleepFormat.needUpper(debt.needMin)) NEED")
                    .font(EditorialType.sleepDebtCaption)
                    .tracking(0.32)
                    .foregroundStyle(palette.mutedInk)
                    .multilineTextAlignment(.trailing)
                    .lineSpacing(1.5)
                    .frame(maxWidth: 160, alignment: .trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }

            EditorialSleepDebtBars(bars: debt.bars)
                .frame(height: 64)
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("14-night sleep debt bars")
                .accessibilityValue("Net debt \(debt.headline)")

            HStack {
                Text("14 NIGHTS AGO")
                Spacer()
                Text("TONIGHT")
            }
            .font(EditorialType.sleepFoot)
            .tracking(0.4)
            .foregroundStyle(palette.mutedInk)
            .padding(.top, 4)

            VStack(spacing: 0) {
                Rectangle()
                    .fill(palette.rule)
                    .frame(height: 1)
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Text("AVG")
                            .foregroundStyle(palette.mutedInk)
                        Text(debt.averageLabel)
                            .foregroundStyle(palette.ink)
                    }
                    Spacer(minLength: 8)
                    Text(debt.underNeedText)
                        .foregroundStyle(palette.ink)
                        .multilineTextAlignment(.trailing)
                }
                .font(EditorialType.sleepVitalDelta)
                .monospacedDigit()
                .padding(.top, 9)
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    // MARK: Trend

    private func trendSection(_ n: EditorialSleepNight) -> some View {
        let trend = n.trend

        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader("30-day total sleep", "Avg \(trend.averageLabel ?? "—")")

            EditorialSleepTrendChart(trend: trend, accent: toneColor(n.verdict.tone))
                .frame(height: 58)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("30-day total sleep trend")
                .accessibilityValue(trend.averageLabel.map { "Average \($0)" } ?? "No average")

            HStack {
                Text("30 DAYS AGO")
                Spacer()
                Text("DASHED · \(EditorialSleepFormat.needUpper(trend.needHours * 60)) NEED")
                Spacer()
                Text("THIS NIGHT")
            }
            .font(EditorialType.sleepFoot)
            .tracking(0.4)
            .foregroundStyle(palette.mutedInk)
            .padding(.top, 2)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "moon")
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(palette.slate)
                .padding(.bottom, 12)
                .accessibilityHidden(true)

            (Text("First night, ")
                .foregroundColor(palette.ink)
             + Text("then the page fills.")
                .italic()
                .foregroundColor(palette.slate))
                .font(EditorialType.sleepEmptyTitle)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            Text("Wear your WHOOP 4.0 overnight and sync. Your hypnogram, stage ledger, typical bands, and sleep debt appear here after one staged night.")
                .font(EditorialType.sleepBody)
                .foregroundStyle(palette.mutedInk)
                .lineSpacing(3.5)
                .padding(.top, 9)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                EditorialRule()
                Text("IMPORT PAST NIGHTS IN CLASSIC NOOP → DATA SOURCES")
                    .font(EditorialType.sleepEmptyNote)
                    .tracking(0.4)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 22)
        .padding(.horizontal, 18)
        .padding(.bottom, 20)
        .background(palette.paper)
        .overlay { dashedBorder() }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.top, 26)
        .padding(.bottom, 34)
    }

    // MARK: - Tone helpers

    private func toneColor(_ tone: EditorialSleepTone) -> Color {
        switch tone {
        case .good: return palette.sage
        case .warn: return palette.amber
        case .neutral: return palette.slate
        case .bad: return palette.hot
        }
    }

    private func vitalToneColor(_ tone: EditorialSleepTone) -> Color {
        switch tone {
        case .good: return palette.sage
        case .bad: return palette.hot
        case .warn: return palette.amber
        case .neutral: return palette.mutedInk
        }
    }

    private func stageColor(_ stage: SleepStage) -> Color {
        switch stage {
        case .deep: return palette.sage
        case .rem: return palette.slate
        case .light: return palette.sageSoft
        case .awake: return palette.amber
        }
    }
}

// MARK: - Hypnogram

/// Four hairline lanes (WAKE top → DEEP bottom) drawn from persisted per-epoch segments.
/// Geometry matches the approved mockup's 330×94 viewBox: labels sit left of the plot, each lane
/// carries a center rule, and four clock ticks fan out from the night's onset.
private struct EditorialSleepHypnogram: View {
    @Environment(\.editorialPalette) private var palette
    let night: EditorialSleepNight

    static let height: CGFloat = 94

    private static let lanes: [SleepStage] = [.awake, .rem, .light, .deep]
    private static let laneLabels = ["WAKE", "REM", "LIGHT", "DEEP"]

    private let left: CGFloat = 35
    private let right: CGFloat = 2
    private let top: CGFloat = 4
    private let laneH: CGFloat = 18
    private let barH: CGFloat = 9

    var body: some View {
        Canvas { context, size in
            let chartH = laneH * CGFloat(Self.lanes.count)
            let plotW = max(1, size.width - left - right)
            let total = max(1, night.timelineDuration)

            for (idx, _) in Self.lanes.enumerated() {
                let centerY = top + CGFloat(idx) * laneH + laneH / 2

                context.fill(
                    Path(CGRect(x: left, y: centerY, width: plotW, height: 1)),
                    with: .color(palette.rule)
                )

                let label = Text(Self.laneLabels[idx])
                    .font(EditorialType.sleepHypnoLabel)
                    .tracking(0.55)
                    .foregroundColor(palette.mutedInk)
                context.draw(
                    label,
                    at: CGPoint(x: 0, y: centerY + barH / 2 - 1.5),
                    anchor: .bottomLeading
                )
            }

            for seg in night.segments where seg.duration > 0.01 {
                guard let laneIdx = Self.lanes.firstIndex(of: seg.stage) else { continue }
                let x = left + CGFloat(seg.start / total) * plotW
                let w = max(1.2, CGFloat(seg.duration / total) * plotW)
                let y = top + CGFloat(laneIdx) * laneH + (laneH - barH) / 2
                context.fill(
                    Path(CGRect(x: x, y: y, width: w, height: barH)),
                    with: .color(stageColor(seg.stage))
                )
            }

            let ticks: [Double] = [0, 1.0 / 3.0, 2.0 / 3.0, 1.0]
            let tickTop = top + chartH + 3
            for (idx, fraction) in ticks.enumerated() {
                let x = left + CGFloat(fraction) * plotW
                context.fill(
                    Path(CGRect(x: x, y: tickTop, width: 1, height: 3)),
                    with: .color(palette.rule)
                )

                let timestamp = night.onsetTs + Int((fraction * total).rounded())
                let label = Text(EditorialSleepFormat.clockLabel(for: timestamp))
                    .font(EditorialType.sleepHypnoTick)
                    .foregroundColor(palette.mutedInk)

                let isFirst = idx == 0
                let isLast = idx == ticks.count - 1
                let anchor: UnitPoint = isFirst ? .bottomLeading : (isLast ? .bottomTrailing : .bottom)
                let labelX: CGFloat = isFirst ? left : (isLast ? left + plotW : x)
                context.draw(
                    label,
                    at: CGPoint(x: labelX, y: Self.height - 1),
                    anchor: anchor
                )
            }
        }
    }

    private func stageColor(_ stage: SleepStage) -> Color {
        switch stage {
        case .deep: return palette.sage
        case .rem: return palette.slate
        case .light: return palette.sageSoft
        case .awake: return palette.amber
        }
    }
}

// MARK: - Stage bar

/// Full-width proportional stage bar used for imported totals-only nights (no timeline to draw):
/// Deep (sage), Light (sage-soft), REM (slate), Awake (amber) over a track.
private struct EditorialSleepStageBar: View {
    @Environment(\.editorialPalette) private var palette
    let totals: EditorialStageTotals
    var height: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            let total = max(1e-6, totals.total)
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(palette.track)
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(palette.sage)
                        .frame(width: width * CGFloat(totals.deep / total))
                    Rectangle()
                        .fill(palette.sageSoft)
                        .frame(width: width * CGFloat(totals.light / total))
                    Rectangle()
                        .fill(palette.slate)
                        .frame(width: width * CGFloat(totals.rem / total))
                    Rectangle()
                        .fill(palette.amber)
                        .frame(width: width * CGFloat(totals.awake / total))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Sleep debt bars

/// 14-night surplus/deficit bars around a center rule. Positive nights grow up in sage; negative
/// nights grow down in amber (hot at ≤ −60m). The selected night is outlined in ink.
private struct EditorialSleepDebtBars: View {
    @Environment(\.editorialPalette) private var palette
    let bars: [EditorialSleepDebtBar]

    private let maxBar: CGFloat = 26
    private let gap: CGFloat = 4

    var body: some View {
        Canvas { context, size in
            let midY = size.height / 2

            context.fill(
                Path(CGRect(x: 0, y: midY, width: size.width, height: 1)),
                with: .color(palette.rule)
            )

            let count = bars.count
            guard count > 0 else { return }

            let available = max(1, size.width - gap * CGFloat(max(0, count - 1)) - 2)
            let colW = available / CGFloat(count)
            let maxUp = max(1, bars.map(\.deltaMin).filter { $0 > 0 }.max() ?? 1)
            let maxDown = max(1, bars.map { -$0.deltaMin }.filter { $0 > 0 }.max() ?? 1)
            let barW = min(10, colW * 0.68)

            for (idx, bar) in bars.enumerated() {
                let colX = 1 + CGFloat(idx) * (colW + gap)
                let centerX = colX + colW / 2

                let rect: CGRect
                let color: Color
                if bar.deltaMin > 0.5 {
                    let h = max(3, CGFloat(bar.deltaMin / maxUp) * maxBar)
                    rect = CGRect(x: centerX - barW / 2, y: midY - h, width: barW, height: h)
                    color = palette.sage
                } else if bar.deltaMin < -0.5 {
                    let h = max(3, CGFloat(-bar.deltaMin / maxDown) * maxBar)
                    rect = CGRect(x: centerX - barW / 2, y: midY, width: barW, height: h)
                    color = bar.deltaMin <= -60 ? palette.hot : palette.amber
                } else {
                    // On-need night: a short neutral tick instead of a fake deficit.
                    rect = CGRect(x: centerX - barW / 2, y: midY, width: barW, height: 3)
                    color = palette.band
                }

                context.fill(Path(rect), with: .color(color))

                if bar.isCurrent {
                    let outline = rect.insetBy(dx: -1.5, dy: -1.5)
                    context.stroke(Path(outline), with: .color(palette.ink), lineWidth: 1)
                }
            }
        }
    }
}

// MARK: - 30-day trend

/// Total sleep per night (hours) with a dashed need reference and a tone-coloured dot on the
/// selected night. The 4.5–9.0h window matches the approved mockup and only widens when the data
/// or need falls outside it.
private struct EditorialSleepTrendChart: View {
    @Environment(\.editorialPalette) private var palette
    let trend: EditorialSleepTrend
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let top: CGFloat = 7
            let bottom: CGFloat = 7
            let values = trend.values
            let need = trend.needHours
            let dataMin = values.min() ?? need
            let dataMax = values.max() ?? need
            let lo = min(4.5, dataMin - 0.25, need - 0.5)
            let hi = max(9.0, dataMax + 0.25, need + 0.5)
            let span = max(1e-6, hi - lo)

            func yPos(_ value: Double) -> CGFloat {
                top + CGFloat(1 - (value - lo) / span) * (h - top - bottom)
            }
            func xPos(_ index: Int) -> CGFloat {
                guard values.count > 1 else { return w }
                return CGFloat(index) / CGFloat(values.count - 1) * w
            }

            // Dashed need reference.
            let needY = yPos(need)
            var needPath = Path()
            needPath.move(to: CGPoint(x: 0, y: needY))
            needPath.addLine(to: CGPoint(x: w, y: needY))
            context.stroke(
                needPath,
                with: .color(palette.rule),
                style: StrokeStyle(lineWidth: 1, dash: [2, 3])
            )

            // Polyline of total sleep.
            if values.count >= 2 {
                var line = Path()
                for (idx, value) in values.enumerated() {
                    let point = CGPoint(x: xPos(idx), y: yPos(value))
                    if idx == 0 {
                        line.move(to: point)
                    } else {
                        line.addLine(to: point)
                    }
                }
                context.stroke(
                    line,
                    with: .color(palette.ink),
                    style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
                )
            }

            // End dot on the selected night.
            if let last = values.last {
                let radius: CGFloat = 2.7
                let dotX = max(radius + 0.5, xPos(max(0, values.count - 1)) - (values.count > 1 ? 1 : 0))
                let rect = CGRect(
                    x: dotX - radius,
                    y: yPos(last) - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(Path(ellipseIn: rect), with: .color(accent))
            }
        }
    }
}

private struct EditorialSleepCorrectionSheet: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let nightLabel: String
    let asleepLabel: String
    let intervals: [EditorialSleepCorrection]
    let undoCorrectionLabel: String?
    let onMarkAwake: (EditorialSleepCorrection) async -> Bool
    let onUndoMarkAwake: () async -> Bool

    @State private var displayedIntervals: [EditorialSleepCorrection]
    @State private var lastRemovedCorrection: EditorialSleepCorrection?
    @State private var workingCorrectionId: Int?
    @State private var isUndoing = false
    @State private var failure: CorrectionFailure?

    private enum CorrectionFailure: String, Identifiable {
        case remove
        case restore

        var id: String { rawValue }
    }

    init(nightLabel: String,
         asleepLabel: String,
         intervals: [EditorialSleepCorrection],
         undoCorrectionLabel: String?,
         onMarkAwake: @escaping (EditorialSleepCorrection) async -> Bool,
         onUndoMarkAwake: @escaping () async -> Bool) {
        self.nightLabel = nightLabel
        self.asleepLabel = asleepLabel
        self.intervals = intervals
        self.undoCorrectionLabel = undoCorrectionLabel
        self.onMarkAwake = onMarkAwake
        self.onUndoMarkAwake = onUndoMarkAwake
        _displayedIntervals = State(initialValue: intervals)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    EditorialKicker(text: "Sleep correction")
                    Spacer()
                    EditorialKicker(text: nightLabel, color: palette.sage)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("Review this night")
                        .font(EditorialType.screenTitle)
                        .foregroundStyle(palette.ink)
                    Spacer(minLength: 8)
                    Button("Done") { dismiss() }
                        .font(EditorialType.caption.weight(.medium))
                        .foregroundStyle(palette.sage)
                        .disabled(workingCorrectionId != nil || isUndoing)
                }
                .padding(.top, 6)

                Text("Choose a period you remember being awake.")
                    .font(EditorialType.body)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)

                EditorialRule()
                    .padding(.top, 16)

                HStack(alignment: .firstTextBaseline) {
                    EditorialKicker(text: "Total asleep")
                    Spacer()
                    Text(asleepLabel)
                        .font(EditorialType.sleepSectionBig)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                }
                .padding(.vertical, 11)

                EditorialSectionHeading(
                    title: "Recorded intervals",
                    bottomInset: EditorialLayout.sectionHeadingGap
                )
                .padding(.top, EditorialLayout.sectionVerticalInset)
                if displayedIntervals.isEmpty {
                    Text("No correctable intervals remain for this night.")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                        .padding(.vertical, 12)
                } else {
                    ForEach(Array(displayedIntervals.enumerated()), id: \.element.id) { index, interval in
                        if index > 0 {
                            EditorialRule()
                        }
                        intervalRow(interval)
                    }
                }

                Text("Marking a period awake removes it from this record and recalculates sleep metrics.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)

                if let undoCorrectionLabel {
                    EditorialRule()
                        .padding(.top, 12)
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.sage)
                        Text("Marked awake · \(undoCorrectionLabel)")
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        Button("Undo") {
                            undoCorrection()
                        }
                        .font(EditorialType.caption.weight(.medium))
                        .foregroundStyle(palette.sage)
                        .disabled(isUndoing || workingCorrectionId != nil)
                    }
                    .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, EditorialLayout.sheetTopInset)
            .padding(.bottom, EditorialLayout.sheetBottomInset)
        }
        .background(palette.background)
        .onChange(of: intervals) { _, updated in
            displayedIntervals = updated
        }
        .alert(item: $failure) { error in
            switch error {
            case .remove:
                Alert(
                    title: Text("Couldn’t remove sleep entry"),
                    dismissButton: .default(Text("OK"))
                )
            case .restore:
                Alert(
                    title: Text("Couldn’t restore sleep entry"),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
    }

    private func intervalRow(_ interval: EditorialSleepCorrection) -> some View {
        let duration = EditorialSleepFormat.hoursMinutes(
            Double(max(0, interval.endTs - interval.startTs)) / 60.0
        )
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(interval.label)
                    .font(EditorialType.sleepBody)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                EditorialKicker(text: duration)
            }
            Button {
                markAwake(interval)
            } label: {
                Group {
                    if workingCorrectionId == interval.id {
                        ProgressView()
                            .tint(palette.hot)
                    } else {
                        Text("Mark this period awake")
                            .font(EditorialType.micro.weight(.medium))
                            .tracking(0.35)
                            .textCase(.uppercase)
                            .foregroundStyle(palette.hot)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: EditorialLayout.controlHitTarget)
                .overlay {
                    Rectangle().stroke(palette.rule, lineWidth: 1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(workingCorrectionId != nil || isUndoing)
            .accessibilityLabel(Text("Mark awake · \(interval.label)"))
        }
        .padding(.vertical, 12)
    }

    private func markAwake(_ interval: EditorialSleepCorrection) {
        guard workingCorrectionId == nil, !isUndoing else { return }
        workingCorrectionId = interval.id
        Task {
            let removed = await onMarkAwake(interval)
            workingCorrectionId = nil
            if removed {
                lastRemovedCorrection = interval
                withAnimation(.easeInOut(duration: 0.18)) {
                    displayedIntervals.removeAll { $0.id == interval.id }
                }
            } else {
                failure = .remove
            }
        }
    }

    private func undoCorrection() {
        guard !isUndoing, workingCorrectionId == nil else { return }
        isUndoing = true
        Task {
            let restored = await onUndoMarkAwake()
            isUndoing = false
            if restored {
                if let lastRemovedCorrection,
                   !displayedIntervals.contains(where: { $0.id == lastRemovedCorrection.id }) {
                    displayedIntervals.append(lastRemovedCorrection)
                    displayedIntervals.sort { $0.startTs < $1.startTs }
                }
                lastRemovedCorrection = nil
            } else {
                failure = .restore
            }
        }
    }
}
#endif
