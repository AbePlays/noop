#if os(iOS)
import SwiftUI
import StrandDesign

/// Root shell for the Editorial × Swiss iPhone UI.
/// Hosts the five native tabs (Today, Body, Sleep, Log, Archive), owns `EditorialDataStore`, and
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

    @StateObject private var store = EditorialDataStore()
    @State private var selectedTab: EditorialTab = .today
    @State private var expandedSignal: SignalKey? = .hrv
    @State private var archiveWindow: EditorialWindow = .d14
    @State private var activeSheet: UtilitySheet?
    @State private var activeCheckIn: EditorialCheckInRequest?
    @State private var sleepDeletionUndo: SleepDeletionSnapshot?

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

            TabView(selection: $selectedTab) {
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
                    canStepBack: store.canStepBackward,
                    canStepForward: store.canStepForward,
                    onStepDay: { store.stepSelectedDay(by: $0) },
                    onJumpToBand: { key in
                        expandedSignal = key
                        selectedTab = .body
                    },
                    onOpenLog: { selectedTab = .log },
                    onOpenArchive: { selectedTab = .archive },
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
                    onRefresh: refreshAll
                )
                .tabItem { Label("Today", systemImage: "square.grid.2x2") }
                .tag(EditorialTab.today)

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

                EditorialSleepView(
                    nights: store.sleepNights,
                    night: store.currentSleepNight,
                    canStepNewer: store.canStepSleepNewer,
                    canStepOlder: store.canStepSleepOlder,
                    onStep: { store.stepSelectedSleepNight(by: $0) },
                    onRefresh: refreshAll,
                    onMarkAwake: markSleepAwake,
                    onUndoMarkAwake: undoSleepCorrection
                )
                .tabItem { Label("Sleep", systemImage: "moon") }
                .tag(EditorialTab.sleep)

                LogTimelineView(
                    summary: store.currentSummary,
                    events: store.timelineEvents(for: store.selectedDayKey),
                    canStepBack: store.canStepBackward,
                    canStepForward: store.canStepForward,
                    onStepDay: { store.stepSelectedDay(by: $0) },
                    onAddNote: { text in
                        await store.addJournalNote(text, repo: repo)
                    },
                    onDeleteJournal: { question in
                        await store.removeJournalEntry(question: question, dayKey: store.selectedDayKey, repo: repo)
                    },
                    onOpenSleep: { dayKey in
                        store.selectSleepNight(forDayKey: dayKey)
                        selectedTab = .sleep
                    },
                    onRefresh: refreshAll
                )
                .tabItem { Label("Log", systemImage: "clock") }
                .tag(EditorialTab.log)

                ArchiveIndexView(
                    summary: store.currentSummary,
                    summaries: store.summaries,
                    recentSummaries: store.recentSummariesNewestFirst,
                    window: $archiveWindow,
                    onSelectDay: { dayKey in
                        store.selectDay(dayKey)
                        selectedTab = .today
                    },
                    onRefresh: refreshAll
                )
                .tabItem { Label("Archive", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(EditorialTab.archive)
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
        .sheet(item: $activeSheet) { sheet in
            utilitySheetView(sheet)
                .editorialSheet(palette: palette)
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

    private func markSleepAwake(_ correction: EditorialSleepCorrection) async -> Bool {
        guard !demoDataEnabled,
              let snapshot = await repo.deleteSleepSession(
                detectedStartTs: correction.detectedStartTs,
                endTs: correction.endTs
              ) else {
            return false
        }
        sleepDeletionUndo = snapshot
        await model.intelligence.analyzeRecent()
        await refreshAll()
        return true
    }

    private func undoSleepCorrection() async -> Bool {
        guard let snapshot = sleepDeletionUndo else { return false }
        guard await repo.undoDeleteSleepSession(snapshot) else { return false }
        sleepDeletionUndo = nil
        await model.intelligence.analyzeRecent()
        await refreshAll()
        return true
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
#endif
