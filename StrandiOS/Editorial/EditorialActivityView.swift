#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

/// Tab 2 — Activity.
/// Editorial × Swiss view over NOOP's workout history, strain, steps, HR zones, and 13-week
/// active-calorie grid, reusing `StartWorkoutSheet`, `LiveWorkoutView`,
/// and `WorkoutDetailView`.
struct EditorialActivityView: View {
    @Environment(\.editorialPalette) private var palette
    @ObservedObject var store: EditorialDataStore
    let onReviewDetectedWorkouts: () -> Void
    let onRefresh: () async -> Void
    let onSaveManualWorkout: (_ row: WorkoutRow, _ replacing: WorkoutRow?) async -> Void

    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = EffortScale.hundred.rawValue

    @State private var selectedWindow: EditorialActivityWindow = .d7
    @State private var sportFilter: String? = nil
    @State private var showManualSheet = false
    @State private var detailTarget: ActivityDetailTarget? = nil

    private var distanceUnitSystem: UnitSystem {
        UnitPrefs.resolveDistance(
            system: UnitSystem(rawValue: unitSystemRaw) ?? .metric,
            override: distanceSystemRaw
        )
    }

    private var digest: EditorialActivityDigest {
        // Touch effortScaleRaw so changing EffortScale in Settings refreshes this view.
        _ = effortScaleRaw
        return store.activityDigest(
            window: selectedWindow,
            sportFilter: sportFilter,
            distanceSystem: distanceUnitSystem
        )
    }

    var body: some View {
        let d = digest
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                masthead(d)
                EditorialRule()
                if !store.detectedWorkouts.isEmpty {
                    EditorialDetectedWorkoutEntry(
                        count: store.detectedWorkouts.count,
                        action: onReviewDetectedWorkouts
                    )
                    EditorialRule()
                }
                actionRow
                EditorialRule()
                if !d.zoneLedger.isEmpty {
                    zonesSection(d)
                    EditorialRule()
                }
                if !d.heatmap.isEmpty {
                    heatmapSection(d)
                    EditorialRule()
                }
                sessionsSection(d)
            }
        }
        .background(palette.background)
        .refreshable {
            await onRefresh()
        }
        .onChange(of: selectedWindow) { _, _ in
            if let sportFilter, !digest.availableSports.contains(sportFilter) {
                self.sportFilter = nil
            }
        }
        .sheet(isPresented: $showManualSheet) {
            EditorialAddWorkoutSheet { row in
                await onSaveManualWorkout(row, nil)
            }
            .editorialSheet(palette: palette, detents: [.large])
        }
        .sheet(item: $detailTarget) { target in
            NavigationStack {
                WorkoutDetailView(row: target.row)
                    .background(StrandPalette.surfaceBase.ignoresSafeArea())
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { detailTarget = nil }
                                .foregroundStyle(StrandPalette.accent)
                        }
                    }
            }
        }
    }

    // MARK: - Masthead

    private func masthead(_ d: EditorialActivityDigest) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                EditorialKicker(text: d.window.kicker)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    ForEach(EditorialActivityWindow.allCases) { win in
                        EditorialChoiceButton(
                            title: win.label,
                            isSelected: selectedWindow == win,
                            accessibilityLabel: "Show \(win.label) activity"
                        ) {
                            selectedWindow = win
                        }
                    }
                }
            }

            HStack(alignment: .bottom, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(d.heroValue)
                        .font(EditorialType.sleepHero)
                        .tracking(-1.4)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    Text(d.heroUnit)
                        .font(EditorialType.sleepHeroUnit)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    EditorialKicker(text: "Active time")
                    Text(d.activeTimeText)
                        .font(EditorialType.sleepPerf)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                }
            }
            .padding(.top, 12)

            verdictText(d)
                .padding(.top, 11)

            HStack(alignment: .top, spacing: 0) {
                metaCell(label: "SESSIONS", value: d.sessionsCountText)
                metaCell(label: d.stepsSublabel, value: d.stepsText)
                metaCell(label: "ACTIVE", value: d.activeKcalText)
                metaCell(label: "DISTANCE", value: d.distanceText)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.top, EditorialLayout.pageTopInset)
        .padding(.bottom, EditorialLayout.sectionVerticalInset)
    }

    private func verdictText(_ d: EditorialActivityDigest) -> some View {
        let accent = d.verdictIsPositive ? palette.sage : palette.amber
        return (
            Text(d.verdictLead).foregroundColor(palette.ink)
            + Text(d.verdictEmphasis).italic().foregroundColor(accent)
            + Text(d.verdictTail).foregroundColor(palette.ink)
        )
        .font(EditorialType.sleepVerdict)
        .lineSpacing(3)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func metaCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(EditorialType.scaleMono)
                .tracking(0.6)
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
            Text(value)
                .font(EditorialType.micro.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Actions

    private var actionRow: some View {
        HStack(spacing: 8) {
            EditorialWorkoutStartButton()
                .frame(maxWidth: .infinity)

            Button {
                showManualSheet = true
            } label: {
                Text("+ ADD WORKOUT")
                    .font(EditorialType.micro.weight(.medium))
                    .tracking(0.7)
                    .foregroundStyle(palette.ink)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 40)
                    .background(palette.paper)
                    .overlay {
                        Rectangle().stroke(palette.rule, lineWidth: 1)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add a workout")
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 12)
    }

    // MARK: - HR Zones

    private func zonesSection(_ d: EditorialActivityDigest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            EditorialSectionHeading(
                title: "Heart-rate zones",
                detail: "\(Int(d.totalZoneMinutes.rounded())) min total"
            )

            GeometryReader { geo in
                let gap: CGFloat = 2
                let count = d.zoneSegments.count
                let available = max(1, geo.size.width - CGFloat(max(0, count - 1)) * gap)
                HStack(spacing: gap) {
                    ForEach(d.zoneSegments) { seg in
                        Rectangle()
                            .fill(zoneColor(seg.tone))
                            .frame(width: max(2, available * CGFloat(seg.fraction)), height: 10)
                    }
                }
            }
            .frame(height: 10)

            VStack(spacing: 0) {
                ForEach(Array(d.zoneLedger.enumerated()), id: \.element.id) { idx, zone in
                    HStack(spacing: 10) {
                        Rectangle()
                            .fill(zoneColor(zone.tone))
                            .frame(width: 8, height: 8)
                        Text(zone.label)
                            .font(EditorialType.body)
                            .foregroundStyle(palette.ink)
                        Spacer()
                        Text("\(zone.percent)%")
                            .font(EditorialType.micro)
                            .monospacedDigit()
                            .foregroundStyle(palette.mutedInk)
                            .frame(width: 38, alignment: .trailing)
                        Text(zone.minutesLabel)
                            .font(EditorialType.dataMono)
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                            .frame(width: 52, alignment: .trailing)
                    }
                    .padding(.vertical, 7)

                    if idx != d.zoneLedger.count - 1 {
                        EditorialRule().opacity(0.65)
                    }
                }
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func zoneColor(_ tone: EditorialActivityZoneTone) -> Color {
        switch tone {
        case .recovery: return palette.mutedInk.opacity(0.45)
        case .endurance: return palette.slate
        case .aerobic: return palette.sage
        case .threshold: return palette.amber
        case .peak: return palette.hot
        }
    }

    // MARK: - 13-week active calorie heatmap

    private func heatmapSection(_ d: EditorialActivityDigest) -> some View {
        let grid = d.heatmap
        let anchorDayKey = store.isDemoMode
            ? (store.summaries.last?.dayKey ?? Repository.localDayKey(Date()))
            : Repository.localDayKey(Date())

        return VStack(alignment: .leading, spacing: 10) {
            EditorialSectionHeading(
                title: "Active calories · 13 weeks",
                detail: d.heatmapAvgKcalText
            )

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(NumberFormatter.localizedString(
                    from: NSNumber(value: Int(grid.total.rounded())),
                    number: .decimal
                ))
                .font(EditorialType.sleepSectionBig)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                Text("kcal")
                    .font(EditorialType.sleepPerfUnit)
                    .foregroundStyle(palette.mutedInk)
                Spacer()
                if grid.streak > 0 {
                    Text("\(grid.streak)d streak")
                        .font(EditorialType.deltaMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.sage)
                }
            }

            HStack(spacing: 3) {
                ForEach(Array(grid.columns.enumerated()), id: \.offset) { _, col in
                    VStack(spacing: 3) {
                        ForEach(0..<col.count, id: \.self) { rowIdx in
                            let cell = col[rowIdx]
                            let isToday = cell.day == anchorDayKey
                            Rectangle()
                                .fill(cell.day == nil ? Color.clear : heatColor(cell.level))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay {
                                    if isToday {
                                        Rectangle().stroke(palette.ink, lineWidth: 1)
                                    }
                                }
                        }
                    }
                }
            }
            .accessibilityLabel("Active calorie heatmap for the last 13 weeks")

            HStack(spacing: 4) {
                Text("LESS")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
                ForEach(0..<5, id: \.self) { lvl in
                    Rectangle()
                        .fill(heatColor(lvl))
                        .frame(width: 9, height: 9)
                }
                Text("MORE")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private func heatColor(_ level: Int) -> Color {
        switch level {
        case 0: return palette.track
        case 1: return palette.amber.opacity(0.28)
        case 2: return palette.amber.opacity(0.52)
        case 3: return palette.amber.opacity(0.78)
        default: return palette.amber
        }
    }

    // MARK: - Sessions

    private func sessionsSection(_ d: EditorialActivityDigest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            EditorialSectionHeading(
                title: "Sessions",
                detail: d.sessions.isEmpty ? nil : "TAP FOR DETAIL"
            )

            if d.availableSports.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        EditorialChoiceButton(
                            title: "ALL",
                            isSelected: sportFilter == nil
                        ) {
                            sportFilter = nil
                        }
                        ForEach(d.availableSports, id: \.self) { sport in
                            EditorialChoiceButton(
                                title: sport.uppercased(),
                                isSelected: sportFilter == sport
                            ) {
                                sportFilter = (sportFilter == sport) ? nil : sport
                            }
                        }
                    }
                }
            }

            if d.sessions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No sessions in this window.")
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Text("Start a live workout above, log one manually, or expand your window to 30D.")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                        .lineSpacing(2.5)
                }
                .padding(.vertical, 16)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(d.sessions.enumerated()), id: \.element.id) { idx, session in
                        Button {
                            detailTarget = ActivityDetailTarget(row: session.row)
                        } label: {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(session.title)
                                        .font(.system(size: 16, weight: .regular, design: .serif))
                                        .foregroundStyle(palette.ink)
                                        .lineLimit(1)
                                    Text("\(session.dateLabel) · \(session.metaLabel)")
                                        .font(EditorialType.scaleMono)
                                        .foregroundStyle(palette.mutedInk)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 8)

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(session.strainText)
                                        .font(EditorialType.dataMono)
                                        .monospacedDigit()
                                        .foregroundStyle(session.hasStrain ? palette.amber : palette.mutedInk)
                                    Text(session.durationText)
                                        .font(EditorialType.scaleMono)
                                        .monospacedDigit()
                                        .foregroundStyle(palette.mutedInk)
                                }

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(palette.mutedInk.opacity(0.6))
                            }
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(session.title), \(session.durationText), strain \(session.strainText)")
                        .accessibilityHint("Opens workout detail")

                        if idx != d.sessions.count - 1 {
                            EditorialRule().opacity(0.7)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }
}

private struct EditorialAddWorkoutSheet: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let onSave: (WorkoutRow) async -> Void

    @State private var sport = ""
    @State private var start: Date
    @State private var durationMin = 45
    @State private var distanceText = ""
    @State private var avgHrText = ""
    @State private var caloriesText = ""
    @State private var isSaving = false
    @FocusState private var focusedNumberField: NumberField?

    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""

    private enum NumberField: Hashable { case distance, avgHr, calories }

    init(onSave: @escaping (WorkoutRow) async -> Void) {
        self.onSave = onSave
        let now = Date()
        _start = State(initialValue: now.addingTimeInterval(-45 * 60))
    }

    private var distanceUnitSystem: UnitSystem {
        UnitPrefs.resolveDistance(
            system: UnitSystem(rawValue: unitSystemRaw) ?? .metric,
            override: distanceSystemRaw
        )
    }

    private var distanceUnit: String { UnitFormatter.distanceUnit(distanceUnitSystem) }

    private var end: Date {
        start.addingTimeInterval(TimeInterval(durationMin * 60))
    }

    private var maxDurationMin: Int {
        max(1, min(24 * 60, Int(Date().timeIntervalSince(start) / 60)))
    }

    private var startBinding: Binding<Date> {
        Binding(
            get: { start },
            set: { picked in
                let latestStart = Date().addingTimeInterval(-TimeInterval(durationMin * 60))
                start = min(picked, latestStart)
            }
        )
    }

    private var durationBinding: Binding<Int> {
        Binding(
            get: { min(durationMin, maxDurationMin) },
            set: { durationMin = min(max(1, $0), maxDurationMin) }
        )
    }

    private var distanceMeters: Double? {
        let text = distanceText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let value = Double(text), value >= 0 else { return nil }
        let kilometers = distanceUnitSystem == .imperial ? value / UnitFormatter.milesPerKilometer : value
        return kilometers * 1_000
    }

    private var averageHr: Int? { Int(avgHrText.trimmingCharacters(in: .whitespaces)) }
    private var calories: Double? { Double(caloriesText.trimmingCharacters(in: .whitespaces)) }

    private var builtRow: WorkoutRow? {
        if !avgHrText.trimmingCharacters(in: .whitespaces).isEmpty && averageHr == nil { return nil }
        if !caloriesText.trimmingCharacters(in: .whitespaces).isEmpty && calories == nil { return nil }
        if !distanceText.trimmingCharacters(in: .whitespaces).isEmpty && distanceMeters == nil { return nil }
        return WorkoutSource.buildManualRowFromSpan(
            start: start,
            end: end,
            sport: sport,
            avgHr: averageHr,
            energyKcal: calories,
            distanceM: distanceMeters
        )
    }

    private var validationNote: String? {
        if sport.trimmingCharacters(in: .whitespaces).isEmpty { return "Choose or enter a sport." }
        if end > Date() { return "The workout can’t end in the future." }
        if end.timeIntervalSince(start) < Double(WorkoutSource.minManualSpanSeconds) {
            return "A workout must be at least 1 minute."
        }
        if !avgHrText.trimmingCharacters(in: .whitespaces).isEmpty,
           averageHr == nil || !(25...250).contains(averageHr ?? -1) {
            return "Average HR must be 25–250 bpm."
        }
        if !caloriesText.trimmingCharacters(in: .whitespaces).isEmpty,
           calories == nil || (calories ?? -1) < 0 || (calories ?? 0) > 20_000 {
            return "Calories must be 0–20,000."
        }
        if !distanceText.trimmingCharacters(in: .whitespaces).isEmpty,
           distanceMeters == nil || (distanceMeters ?? -1) < 0 || (distanceMeters ?? 0) > 1_000_000 {
            return distanceUnitSystem == .imperial
                ? "Distance must be 0–621 mi."
                : "Distance must be 0–1,000 km."
        }
        return builtRow == nil ? "Check the workout details and try again." : nil
    }

    private var sportChoices: [String] {
        let query = sport.trimmingCharacters(in: .whitespaces)
        let choices = query.isEmpty
            ? RecentSportsPrefs.recent() + WorkoutCatalog.all.map(\.name)
            : WorkoutCatalog.matching(query).map(\.name)
        var seen = Set<String>()
        return choices.filter { seen.insert($0.lowercased()).inserted }.prefix(8).map { $0 }
    }

    private var durationLabel: String {
        let hours = durationBinding.wrappedValue / 60
        let minutes = durationBinding.wrappedValue % 60
        if hours > 0 && minutes > 0 { return "\(hours)h \(minutes)m" }
        if hours > 0 { return "\(hours)h" }
        return "\(minutes)m"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EditorialKicker(text: "Activity")
                HStack(alignment: .firstTextBaseline) {
                    Text("Add workout")
                        .font(EditorialType.screenTitle)
                        .foregroundStyle(palette.ink)
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .font(EditorialType.caption.weight(.medium))
                        .foregroundStyle(palette.sage)
                        .disabled(isSaving)
                }
                .padding(.top, 6)
                Text("Log a session you tracked elsewhere.")
                    .font(EditorialType.body)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)

                EditorialRule()
                    .padding(.top, 16)

                EditorialSectionHeading(title: "Session", bottomInset: EditorialLayout.sectionHeadingGap)
                    .padding(.top, EditorialLayout.sectionVerticalInset)
                formField("Sport · required") {
                    TextField("e.g. Running, Football", text: $sport)
                        .font(EditorialType.body)
                        .foregroundStyle(palette.ink)
                        .textInputAutocapitalization(.words)
                        .padding(.horizontal, 11)
                        .frame(minHeight: 42)
                        .background(palette.paper)
                        .overlay { Rectangle().stroke(palette.rule, lineWidth: 1) }
                        .accessibilityLabel("Sport")
                    if !sportChoices.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(sportChoices, id: \.self) { choice in
                                    EditorialChoiceButton(
                                        title: choice,
                                        isSelected: choice.caseInsensitiveCompare(sport) == .orderedSame
                                    ) { sport = choice }
                                }
                            }
                        }
                    }
                }
                EditorialRule()

                formField("Start") {
                    DatePicker("Start date and time", selection: startBinding, in: ...Date(),
                               displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .tint(palette.sage)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                EditorialRule()

                formField("Duration") {
                    HStack(spacing: 8) {
                        durationButton(symbol: "minus", enabled: durationBinding.wrappedValue > 1) {
                            durationBinding.wrappedValue = max(1, durationBinding.wrappedValue - 5)
                        }
                        Text(durationLabel)
                            .font(EditorialType.dataMono)
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                            .frame(minWidth: 72)
                        durationButton(symbol: "plus", enabled: durationBinding.wrappedValue < maxDurationMin) {
                            durationBinding.wrappedValue = min(maxDurationMin, durationBinding.wrappedValue + 5)
                        }
                        Spacer(minLength: 4)
                        Text("Ends \(EditorialSleepFormat.timeFormatter.string(from: end))")
                            .font(EditorialType.micro)
                            .foregroundStyle(palette.mutedInk)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Workout duration")
                }
                EditorialRule()

                EditorialSectionHeading(title: "Optional details", bottomInset: EditorialLayout.sectionHeadingGap)
                    .padding(.top, EditorialLayout.sectionVerticalInset)
                formField("Distance") {
                    numberField("optional", text: $distanceText, unit: distanceUnit, field: .distance)
                }
                EditorialRule()
                formField("Average heart rate") {
                    numberField("optional", text: $avgHrText, unit: "bpm", field: .avgHr)
                }
                EditorialRule()
                formField("Calories") {
                    numberField("optional", text: $caloriesText, unit: "kcal", field: .calories)
                }

                if let validationNote {
                    Text(validationNote)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.amber)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                }
            }
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, EditorialLayout.sheetTopInset)
            .padding(.bottom, 18)
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneToolbar($focusedNumberField)
        .background(palette.background)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: save) {
                HStack(spacing: 7) {
                    if isSaving { ProgressView().tint(palette.background) }
                    Text("Add workout")
                        .font(EditorialType.body.weight(.medium))
                }
                .foregroundStyle(builtRow == nil ? palette.mutedInk : palette.background)
                .frame(maxWidth: .infinity, minHeight: EditorialLayout.controlHitTarget)
                .background(builtRow == nil ? palette.paper : palette.sage)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isSaving || builtRow == nil)
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(palette.background)
        }
    }

    private func formField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            EditorialKicker(text: label)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
    }

    private func durationButton(symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(enabled ? palette.ink : palette.mutedInk.opacity(0.4))
                .frame(width: EditorialLayout.controlHitTarget, height: EditorialLayout.controlHitTarget)
                .overlay { Rectangle().stroke(palette.rule, lineWidth: 1) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(symbol == "plus" ? "Increase duration" : "Decrease duration")
    }

    private func numberField(_ placeholder: String, text: Binding<String>, unit: String, field: NumberField) -> some View {
        HStack(spacing: 5) {
            TextField(placeholder, text: text)
                .font(EditorialType.dataMono)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .keyboardType(.decimalPad)
                .focused($focusedNumberField, equals: field)
            Text(unit)
                .font(EditorialType.micro)
                .foregroundStyle(palette.mutedInk)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 42)
        .background(palette.paper)
        .overlay { Rectangle().stroke(palette.rule, lineWidth: 1) }
    }

    private func save() {
        guard let row = builtRow, !isSaving else { return }
        RecentSportsPrefs.recordSelection(row.sport)
        isSaving = true
        Task {
            await onSave(row)
            isSaving = false
            dismiss()
        }
    }
}

private struct ActivityDetailTarget: Identifiable {
    let id = UUID()
    let row: WorkoutRow
}

/// Isolated leaf for live-workout start so 1Hz `AppModel` heart-rate ticks never re-render
/// `EditorialActivityView` itself.
private struct EditorialWorkoutStartButton: View {
    @Environment(\.editorialPalette) private var palette
    @EnvironmentObject private var model: AppModel
    @State private var showLiveWorkout = false
    @State private var showStartSport = false

    var body: some View {
        Button {
            if model.activeWorkout == nil {
                showStartSport = true
            } else {
                showLiveWorkout = true
            }
        } label: {
            Text(model.activeWorkout == nil ? "START WORKOUT" : "ACTIVE WORKOUT")
                .font(EditorialType.micro.weight(.semibold))
                .tracking(0.7)
                .foregroundStyle(palette.background)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 40)
                .background(model.activeWorkout == nil ? palette.ink : palette.sage)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.activeWorkout == nil ? "Start a live workout" : "View active workout")
        .sheet(isPresented: $showLiveWorkout) {
            LiveWorkoutView(onClose: { showLiveWorkout = false })
                .environmentObject(model.live)
        }
        .workoutSelectionCover(isPresented: $showStartSport) {
            StartWorkoutSheet { name in
                model.startWorkout(sport: name)
                showLiveWorkout = true
            }
        }
    }
}
#endif
