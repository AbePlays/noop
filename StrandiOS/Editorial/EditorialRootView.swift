#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import WhoopStore

/// Root shell for the Editorial × Swiss iPhone UI.
/// Hosts the five native tabs (Today, Activity, Sleep, Body, More), owns `EditorialDataStore`, and
/// routes utility actions (Devices, Live HR, Settings, Classic NOOP UI) into upstream sheets so
/// zero pairing, firmware, or settings logic is duplicated.
struct EditorialRootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var ble: BLEManager
    @EnvironmentObject private var live: LiveState
    @EnvironmentObject private var repo: Repository
    @Environment(\.colorScheme) private var systemColorScheme

    @AppStorage(EditorialAppearance.storageKey) private var appearanceRaw = EditorialAppearance.system.rawValue
    @AppStorage(EditorialDemoData.storageKey) private var demoDataEnabled = false
    @AppStorage(PuffinExperiment.autoDetectWorkoutsKey) private var autoDetectWorkoutsEnabled = false

    @StateObject private var store = EditorialDataStore()
    @State private var selectedTab: EditorialTab = .today
    @State private var morePath: [EditorialMoreRoute] = []
    @State private var expandedSignal: SignalKey? = .hrv
    @State private var archiveWindow: EditorialWindow = .d14
    @State private var activeSheet: UtilitySheet?
    @State private var activeCheckIn: EditorialCheckInRequest?
    @State private var detectedPrefillTarget: DetectedPrefillTarget?
    @State private var isSavingDetectedWorkout = false

    let onSwitchToClassic: () -> Void

    private var appearance: EditorialAppearance {
        EditorialAppearance(rawValue: appearanceRaw) ?? .system
    }

    private var tone: EditorialTone {
        appearance.resolvedTone(systemScheme: systemColorScheme)
    }

    private var palette: EditorialPalette {
        EditorialPalette.resolve(tone)
    }

    private var batteryText: String? {
        if demoDataEnabled { return "74%" }
        guard live.activeIsWhoop, let pct = live.batteryPct else { return nil }
        return "\(Int(pct.rounded()))%"
    }

    private var statusText: String {
        if demoDataEnabled { return "Sample" }
        if live.backfilling { return "Syncing…" }
        guard let last = live.lastSyncedAt else {
            return live.connected ? "Connected" : "Offline"
        }
        let elapsed = max(0, Int(Date().timeIntervalSince1970 - last))
        if elapsed < 60 { return "Just now" }
        if elapsed < 3600 { return "\(elapsed / 60)m ago" }
        return "\(elapsed / 3600)h ago"
    }

    private var tabSelection: Binding<EditorialTab> {
        Binding(
            get: { selectedTab },
            set: { next in
                if next == .more && selectedTab == .more && !morePath.isEmpty {
                    morePath.removeAll()
                } else {
                    selectedTab = next
                }
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            EditorialTopBar(
                deviceLabel: demoDataEnabled ? "WHOOP 4.0" : (live.activeIsWhoop ? "WHOOP 4.0" : "Device"),
                batteryText: batteryText,
                statusText: statusText,
                isConnected: demoDataEnabled ? true : live.connected,
                isSyncing: demoDataEnabled ? false : live.backfilling,
                isDemoMode: demoDataEnabled,
                onSync: {
                    guard !demoDataEnabled else { return }
                    ble.requestSync(.manual)
                    Task {
                        await repo.refresh()
                        await store.reload(from: repo, demoMode: false)
                    }
                },
                onOpenDevices: { activeSheet = .devices },
                onOpenLive: { activeSheet = .live },
                onOpenSettings: { activeSheet = .editorialSettings },
                onSwitchToClassic: onSwitchToClassic
            )

            TabView(selection: tabSelection) {
                TodayEditorialView(
                    summary: store.currentSummary,
                    baselines: store.baselines(window: .d14),
                    sleepDebt: store.sleepDebt(forDayKey: store.selectedDayKey),
                    dailyPlan: store.dailyPlan(forDayKey: store.selectedDayKey),
                    behaviorInsight: store.strongestBehaviorInsight(),
                    digest: store.todayDigest(
                        forDayKey: store.selectedDayKey,
                        behaviorInsight: store.strongestBehaviorInsight()
                    ),
                    detectedWorkout: store.detectedWorkout,
                    isSavingDetected: isSavingDetectedWorkout,
                    canStepBack: store.canStepBackward,
                    canStepForward: store.canStepForward,
                    onStepDay: { store.stepSelectedDay(by: $0) },
                    onJumpToBand: { key in
                        expandedSignal = key
                        selectedTab = .body
                    },
                    onOpenActivity: { selectedTab = .activity },
                    onOpenLog: {
                        morePath = [.log]
                        selectedTab = .more
                    },
                    onOpenArchive: {
                        morePath = [.archive]
                        selectedTab = .more
                    },
                    onOpenSleep: {
                        store.selectSleepNight(forDayKey: store.selectedDayKey)
                        selectedTab = .sleep
                    },
                    onOpenCheckIn: { focusedQuestion in
                        activeCheckIn = EditorialCheckInRequest(
                            dayKey: store.selectedDayKey,
                            focusedQuestion: focusedQuestion
                        )
                    },
                    onPickSportDetected: { candidate in
                        detectedPrefillTarget = DetectedPrefillTarget(candidate: candidate)
                    },
                    onQuickSaveDetected: quickSaveDetectedWorkout,
                    onDismissDetected: dismissDetectedWorkout,
                    onRefresh: refreshAll
                )
                .tabItem { Label("Today", systemImage: "square.grid.2x2") }
                .tag(EditorialTab.today)

                EditorialActivityView(
                    store: store,
                    isSavingDetected: isSavingDetectedWorkout,
                    onPickSportDetected: { candidate in
                        detectedPrefillTarget = DetectedPrefillTarget(candidate: candidate)
                    },
                    onQuickSaveDetected: quickSaveDetectedWorkout,
                    onDismissDetected: dismissDetectedWorkout,
                    onRefresh: refreshAll,
                    onSaveManualWorkout: saveManualWorkout
                )
                .tabItem { Label("Activity", systemImage: "figure.run") }
                .tag(EditorialTab.activity)

                EditorialSleepView(
                    nights: store.sleepNights,
                    night: store.currentSleepNight,
                    canStepNewer: store.canStepSleepNewer,
                    canStepOlder: store.canStepSleepOlder,
                    onStep: { store.stepSelectedSleepNight(by: $0) },
                    onRefresh: refreshAll,
                    onApplyInclusions: applySleepInclusions
                )
                .tabItem { Label("Sleep", systemImage: "moon") }
                .tag(EditorialTab.sleep)

                BodyBaselineView(
                    summary: store.currentSummary,
                    baselinesProvider: { store.baselines(window: $0) },
                    vo2Max: store.vo2Max,
                    expandedSignal: $expandedSignal,
                    onOpenLive: { openAfterDismiss(.live) },
                    onRefresh: refreshAll
                )
                .tabItem { Label("Body", systemImage: "slider.horizontal.3") }
                .tag(EditorialTab.body)

                EditorialMoreView(
                    store: store,
                    path: $morePath,
                    archiveWindow: $archiveWindow,
                    onSelectArchiveDay: { dayKey in
                        store.selectDay(dayKey)
                        morePath.removeAll()
                        selectedTab = .today
                    },
                    onOpenSleep: { dayKey in
                        store.selectSleepNight(forDayKey: dayKey)
                        morePath.removeAll()
                        selectedTab = .sleep
                    },
                    onOpenLive: { activeSheet = .live },
                    onOpenDevices: { activeSheet = .devices },
                    onOpenSettings: { activeSheet = .editorialSettings },
                    onAddNote: { text in
                        await store.addJournalNote(text, repo: repo)
                    },
                    onDeleteJournal: { question in
                        await store.removeJournalEntry(question: question, dayKey: store.selectedDayKey, repo: repo)
                    },
                    onRefresh: refreshAll
                )
                .tabItem { Label("More", systemImage: "ellipsis") }
                .tag(EditorialTab.more)
            }
            .tint(palette.sage)
        }
        .background(palette.background.ignoresSafeArea())
        .environment(\.editorialPalette, palette)
        .preferredColorScheme(appearance.colorScheme)
        .task {
            await refreshAll()
        }
        .onChangeCompat(of: repo.refreshSeq) { _ in
            guard !demoDataEnabled else { return }
            Task { await store.reload(from: repo, demoMode: false) }
        }
        .onChangeCompat(of: demoDataEnabled) { enabled in
            Task { await store.reload(from: repo, demoMode: enabled) }
        }
        .onChangeCompat(of: autoDetectWorkoutsEnabled) { _ in
            Task { await store.reloadDetectedWorkout(from: repo) }
        }
        .sheet(item: $activeSheet) { sheet in
            utilitySheetView(sheet)
                .editorialSheet(palette: palette)
        }
        .sheet(item: $detectedPrefillTarget) { target in
            ManualWorkoutSheet(editing: target.prefillRow) { row, _ in
                Task {
                    await savePrefilledDetectedWorkout(row, candidate: target.candidate)
                }
            }
        }
        .sheet(item: $activeCheckIn) { request in
            let answers = store.checkInAnswers(forDayKey: request.dayKey)
            EditorialCheckInSheet(
                dayKey: request.dayKey,
                focusedQuestion: request.focusedQuestion,
                initialAnswers: answers,
                onSave: { question, answer in
                    await store.saveCheckInAnswer(
                        question: question,
                        answer: answer,
                        dayKey: request.dayKey,
                        repo: repo
                    )
                },
                onClear: { question in
                    await store.clearCheckInAnswer(
                        question: question,
                        dayKey: request.dayKey,
                        repo: repo
                    )
                }
            )
            .environment(\.editorialPalette, palette)
            .editorialSheet(palette: palette)
        }
    }

    private func refreshAll() async {
        if !demoDataEnabled {
            await repo.refresh()
        }
        await store.reload(from: repo, demoMode: demoDataEnabled)
    }

    private func applySleepInclusions(_ changes: [SleepInclusionChange]) async -> Bool {
        guard !demoDataEnabled,
              await repo.applySleepInclusionChanges(changes) else {
            return false
        }
        await model.intelligence.analyzeRecent()
        await refreshAll()
        return true
    }

    private func saveManualWorkout(_ row: WorkoutRow, replacing: WorkoutRow?) async {
        guard !demoDataEnabled else { return }
        await repo.saveManualWorkout(row, replacing: replacing)
        await model.intelligence.analyzeRecent()
        await refreshAll()
    }

    private func quickSaveDetectedWorkout(_ candidate: DetectedWorkout) async {
        isSavingDetectedWorkout = true
        defer { isSavingDetectedWorkout = false }
        if demoDataEnabled {
            store.clearDetectedWorkout(markDemoHandled: true)
            return
        }
        if await repo.saveDetectedWorkout(candidate) {
            await model.intelligence.analyzeRecent()
            await refreshAll()
        }
    }

    private func savePrefilledDetectedWorkout(_ row: WorkoutRow, candidate: DetectedWorkout) async {
        isSavingDetectedWorkout = true
        defer { isSavingDetectedWorkout = false }
        if demoDataEnabled {
            store.clearDetectedWorkout(markDemoHandled: true)
            return
        }
        await repo.saveManualWorkout(row, replacing: nil)
        repo.dismissDetectedSuggestion(candidate)
        await model.intelligence.analyzeRecent()
        await refreshAll()
    }

    private func dismissDetectedWorkout(_ candidate: DetectedWorkout) {
        if !demoDataEnabled {
            repo.dismissDetectedSuggestion(candidate)
        }
        store.clearDetectedWorkout(markDemoHandled: true)
    }

    private func openAfterDismiss(_ target: UtilitySheet) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            activeSheet = target
        }
    }

    @ViewBuilder
    private func utilitySheetView(_ sheet: UtilitySheet) -> some View {
        switch sheet {
        case .editorialSettings:
            EditorialSettingsView(
                demoDataEnabled: $demoDataEnabled,
                appearanceRaw: $appearanceRaw,
                onOpenDevices: { openAfterDismiss(.devices) },
                onOpenLive: { openAfterDismiss(.live) },
                onOpenUpstreamSettings: { openAfterDismiss(.settings) },
                onSwitchToClassic: onSwitchToClassic
            )
            .environment(\.editorialPalette, palette)
        case .devices, .live, .settings:
            NavigationStack {
                Group {
                    switch sheet {
                    case .devices: DevicesView()
                    case .live:
                        EditorialLiveView(
                            onOpenDevices: { openAfterDismiss(.devices) }
                        )
                        .environment(\.editorialPalette, palette)
                    case .settings: SettingsView()
                    case .editorialSettings: EmptyView()
                    }
                }
                .background(StrandPalette.surfaceBase.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { activeSheet = nil }
                            .foregroundStyle(StrandPalette.accent)
                    }
                }
            }
        }
    }
}

private enum UtilitySheet: String, Identifiable {
    case editorialSettings, devices, live, settings
    var id: String { rawValue }
}

private struct DetectedPrefillTarget: Identifiable {
    let id = UUID()
    let candidate: DetectedWorkout

    var prefillRow: WorkoutRow {
        WorkoutRow(
            startTs: candidate.startSec,
            endTs: candidate.endSec,
            sport: "",
            source: "manual",
            durationS: Double(max(60, candidate.endSec - candidate.startSec)),
            energyKcal: nil,
            avgHr: candidate.avgBpm,
            maxHr: candidate.peakBpm,
            strain: nil,
            distanceM: nil,
            zonesJSON: nil,
            notes: nil,
            steps: nil
        )
    }
}
#endif
