#if os(iOS)
import SwiftUI
import StrandDesign

/// Root shell for the Editorial × Swiss iPhone UI.
/// Hosts the four tabs (Today, Body, Log, Archive), owns `EditorialDataStore`, and routes
/// utility actions (Devices, Live HR, Settings, Classic NOOP UI) into upstream sheets so
/// zero pairing, firmware, or settings logic is duplicated.
struct EditorialRootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var ble: BLEManager
    @EnvironmentObject private var live: LiveState
    @EnvironmentObject private var repo: Repository

    @AppStorage(EditorialTone.storageKey) private var toneRaw = EditorialTone.daylight.rawValue

    @StateObject private var store = EditorialDataStore()
    @State private var selectedTab: EditorialTab = .today
    @State private var expandedSignal: SignalKey? = .hrv
    @State private var archiveWindow: EditorialWindow = .d14
    @State private var activeSheet: UtilitySheet?

    let onSwitchToClassic: () -> Void

    private var tone: EditorialTone {
        EditorialTone(rawValue: toneRaw) ?? .daylight
    }

    private var palette: EditorialPalette {
        EditorialPalette.resolve(tone)
    }

    private var batteryText: String? {
        guard live.activeIsWhoop, let pct = live.batteryPct else { return nil }
        return "\(Int(pct.rounded()))%"
    }

    private var statusText: String {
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
                deviceLabel: live.activeIsWhoop ? "WHOOP 4.0" : "Device",
                batteryText: batteryText,
                statusText: statusText,
                isConnected: live.connected,
                isSyncing: live.backfilling,
                tone: tone,
                onToggleTone: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        toneRaw = tone.toggled().rawValue
                    }
                },
                onSync: {
                    ble.requestSync(.manual)
                    Task {
                        await repo.refresh()
                        await store.reload(from: repo)
                    }
                },
                onOpenDevices: { activeSheet = .devices },
                onOpenLive: { activeSheet = .live },
                onOpenSettings: { activeSheet = .settings },
                onSwitchToClassic: onSwitchToClassic
            )

            TabView(selection: $selectedTab) {
                TodayEditorialView(
                    summary: store.currentSummary,
                    eventCount: store.timelineEvents(for: store.selectedDayKey).count,
                    canStepBack: store.canStepBackward,
                    canStepForward: store.canStepForward,
                    onStepDay: { store.stepSelectedDay(by: $0) },
                    onJumpToBand: { key in
                        expandedSignal = key
                        selectedTab = .body
                    },
                    onOpenLog: { selectedTab = .log },
                    onOpenArchive: { selectedTab = .archive },
                    onRefresh: refreshAll
                )
                .tabItem { Label("Today", systemImage: "square.grid.2x2") }
                .tag(EditorialTab.today)

                BodyBaselineView(
                    summary: store.currentSummary,
                    baselines: store.baselines(window: .d14),
                    expandedSignal: $expandedSignal,
                    onRefresh: refreshAll
                )
                .tabItem { Label("Body", systemImage: "slider.horizontal.3") }
                .tag(EditorialTab.body)

                LogTimelineView(
                    summary: store.currentSummary,
                    events: store.timelineEvents(for: store.selectedDayKey),
                    onAddNote: { text in
                        await store.addJournalNote(text, repo: repo)
                    },
                    onDeleteJournal: { question in
                        await store.removeJournalEntry(question: question, dayKey: store.selectedDayKey, repo: repo)
                    },
                    onRefresh: refreshAll
                )
                .tabItem { Label("Log", systemImage: "clock") }
                .tag(EditorialTab.log)

                ArchiveIndexView(
                    summary: store.currentSummary,
                    recentSummaries: store.recentSummariesNewestFirst,
                    window: $archiveWindow,
                    seriesProvider: { key, win in store.series(for: key, window: win) },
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
        .preferredColorScheme(tone.colorScheme)
        .task {
            await refreshAll()
        }
        .onChangeCompat(of: repo.refreshSeq) { _ in
            Task { await store.reload(from: repo) }
        }
        .sheet(item: $activeSheet) { sheet in
            utilitySheetView(sheet)
        }
    }

    private func refreshAll() async {
        await repo.refresh()
        await store.reload(from: repo)
    }

    @ViewBuilder
    private func utilitySheetView(_ sheet: UtilitySheet) -> some View {
        NavigationStack {
            Group {
                switch sheet {
                case .devices: DevicesView()
                case .live: LiveView()
                case .settings: SettingsView()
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

private enum UtilitySheet: String, Identifiable {
    case devices, live, settings
    var id: String { rawValue }
}
#endif
