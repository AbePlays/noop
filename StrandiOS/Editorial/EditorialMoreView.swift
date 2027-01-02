#if os(iOS)
import SwiftUI

/// Tab 5 — More.
/// Editorial × Swiss index hosting Log, Archive, Live Heart Rate, Devices, and Settings.
struct EditorialMoreView: View {
    @Environment(\.editorialPalette) private var palette
    @ObservedObject var store: EditorialDataStore
    @Binding var path: [EditorialMoreRoute]
    @Binding var archiveWindow: EditorialWindow
    let onSelectArchiveDay: (String) -> Void
    let onOpenSleep: (String) -> Void
    let onOpenLive: () -> Void
    let onOpenDevices: () -> Void
    let onOpenSettings: () -> Void
    let onAddNote: (String) async -> Void
    let onDeleteJournal: (String) async -> Void
    let onRefresh: () async -> Void

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    EditorialPageHeading(
                        kicker: "Index",
                        title: "More",
                        subtitle: "Daily log, multi-week trends, and strap tools."
                    )
                    .padding(.horizontal, EditorialLayout.horizontalInset)
                    .padding(.top, EditorialLayout.pageTopInset)
                    .padding(.bottom, EditorialLayout.sectionVerticalInset)

                    EditorialRule()

                    groupHeader("JOURNALS & TRENDS")
                    EditorialRule()
                    navigationRow(
                        title: "Log",
                        subtitle: "Daily timeline, workouts, habits & notes",
                        badge: store.currentSummary?.shortDateLabel.uppercased()
                    ) {
                        path.append(.log)
                    }
                    EditorialRule()
                    navigationRow(
                        title: "Archive",
                        subtitle: "7D · 14D · 30D recovery, sleep, HRV & strain",
                        badge: archiveWindow.label
                    ) {
                        path.append(.archive)
                    }
                    EditorialRule()

                    groupHeader("STRAP & APP")
                        .padding(.top, EditorialLayout.sectionGroupGap)
                    EditorialRule()
                    EditorialMoreLiveRow(onTap: onOpenLive)
                    EditorialRule()
                    EditorialMoreDeviceRow(
                        isDemoMode: store.isDemoMode,
                        onTap: onOpenDevices
                    )
                    EditorialRule()
                    navigationRow(
                        title: "Settings",
                        subtitle: "Appearance, units, Apple Health & Classic UI",
                        badge: nil,
                        action: onOpenSettings
                    )
                    EditorialRule()
                }
                .padding(.bottom, 24)
            }
            .background(palette.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: EditorialMoreRoute.self) { route in
                destinationView(route)
            }
        }
    }

    private func groupHeader(_ text: String) -> some View {
        EditorialSectionHeading(title: text)
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 12)
    }

    private func navigationRow(
        title: String,
        subtitle: String,
        badge: String?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 17, weight: .regular, design: .serif))
                        .foregroundStyle(palette.ink)
                    Text(subtitle)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if let badge, !badge.isEmpty {
                    Text(badge)
                        .font(EditorialType.scaleMono)
                        .foregroundStyle(palette.sage)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay {
                            Rectangle().stroke(palette.rule, lineWidth: 1)
                        }
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func destinationView(_ route: EditorialMoreRoute) -> some View {
        Group {
            switch route {
            case .log:
                LogTimelineView(
                    summary: store.currentSummary,
                    events: store.timelineEvents(for: store.selectedDayKey),
                    canStepBack: store.canStepBackward,
                    canStepForward: store.canStepForward,
                    onStepDay: { store.stepSelectedDay(by: $0) },
                    onAddNote: onAddNote,
                    onDeleteJournal: onDeleteJournal,
                    onOpenSleep: onOpenSleep,
                    onRefresh: onRefresh
                )
                .navigationTitle("Log")
            case .archive:
                ArchiveIndexView(
                    summary: store.currentSummary,
                    summaries: store.summaries,
                    recentSummaries: store.recentSummariesNewestFirst,
                    window: $archiveWindow,
                    onSelectDay: onSelectArchiveDay,
                    onRefresh: onRefresh
                )
                .navigationTitle("Archive")
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(palette.background, for: .navigationBar)
    }
}

/// Isolated leaf for Live HR readout so 1Hz ticks do not re-render `EditorialMoreView`.
private struct EditorialMoreLiveRow: View {
    @Environment(\.editorialPalette) private var palette
    @EnvironmentObject private var live: LiveState
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Live Heart Rate")
                        .font(.system(size: 17, weight: .regular, design: .serif))
                        .foregroundStyle(palette.ink)
                    Text("Real-time BPM & R-R stream")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 8)

                if live.connected, let bpm = live.heartRate {
                    Text("\(bpm) BPM")
                        .font(EditorialType.scaleMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.sage)
                } else {
                    Text(live.connected ? "READY" : "OFFLINE")
                        .font(EditorialType.scaleMono)
                        .foregroundStyle(palette.mutedInk)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Isolated leaf for device connection/battery status in More.
private struct EditorialMoreDeviceRow: View {
    @Environment(\.editorialPalette) private var palette
    @EnvironmentObject private var live: LiveState
    let isDemoMode: Bool
    let onTap: () -> Void

    private var subtitle: String {
        if isDemoMode { return "WHOOP 4.0 · sample preview" }
        if live.connected {
            return live.activeIsWhoop ? "WHOOP 4.0 · connected" : "Strap connected"
        }
        return "Bond & device management"
    }

    private var badge: String? {
        if isDemoMode { return "74%" }
        guard live.activeIsWhoop, let pct = live.batteryPct else { return nil }
        return "\(Int(pct.rounded()))%"
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Devices & Pairing")
                        .font(.system(size: 17, weight: .regular, design: .serif))
                        .foregroundStyle(palette.ink)
                    Text(subtitle)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }

                Spacer(minLength: 8)

                if let badge {
                    Text(badge)
                        .font(EditorialType.scaleMono)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay {
                            Rectangle().stroke(palette.rule, lineWidth: 1)
                        }
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.mutedInk)
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
