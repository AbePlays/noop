#if os(iOS)
import SwiftUI

/// Tab 4 — Index Sheet.
/// Printed lab-report aesthetic: crisp hairline metric table with inline sparklines,
/// 7D/14D/30D window toggle, and a tappable recent-days index that switches the whole app.
struct ArchiveIndexView: View {
    @Environment(\.editorialPalette) private var palette
    let summary: DaySummary?
    let recentSummaries: [DaySummary]
    @Binding var window: EditorialWindow
    let seriesProvider: (SignalKey, EditorialWindow) -> [Double]
    let onSelectDay: (String) -> Void
    let onRefresh: () async -> Void

    private let tableKeys: [SignalKey] = [.hrv, .rhr, .sleepDuration, .strain, .respRate]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                windowToggle
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                EditorialRule(strong: true)

                ForEach(tableKeys) { key in
                    indexRow(for: key)
                    EditorialRule()
                }

                recentDaysSection
                    .padding(.top, 22)
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 18)
        }
        .background(palette.background)
        .refreshable {
            await onRefresh()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                let noLabel = summary?.indexNumber.map { "NO. \($0)" } ?? "INDEX"
                EditorialKicker(text: "\(noLabel) · \(summary?.upperDateLabel ?? "")")
                Spacer()
                EditorialKicker(text: "WHOOP 4.0")
            }

            HStack(alignment: .bottom, spacing: 12) {
                HStack(alignment: .top, spacing: 2) {
                    Text(summary?.recoveryPct.map { "\($0)" } ?? "—")
                        .font(EditorialType.archiveBig)
                        .monospacedDigit()
                        .foregroundStyle(palette.ink)
                    if let delta = summary?.recoveryDelta7d {
                        Text(delta > 0 ? "↑" : (delta < 0 ? "↓" : "→"))
                            .font(.system(size: 18, weight: .regular, design: .serif))
                            .foregroundStyle(delta > 0 ? palette.sage : (delta < 0 ? palette.hot : palette.mutedInk))
                            .padding(.top, 8)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Recovery Index")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.ink)
                    if let s = summary {
                        let sleep = s.sleep?.totalLabel ?? "— sleep"
                        let hrv = s.signals[.hrv].map { "\($0.formattedValue) ms HRV" } ?? "— HRV"
                        Text("\(sleep) · \(hrv)")
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.mutedInk)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
        }
    }

    private var windowToggle: some View {
        HStack(spacing: 14) {
            ForEach(EditorialWindow.allCases) { w in
                let isSelected = window == w
                Button {
                    window = w
                } label: {
                    Text(w.label)
                        .font(EditorialType.micro)
                        .tracking(0.5)
                        .foregroundStyle(isSelected ? palette.ink : palette.mutedInk)
                        .padding(.bottom, 3)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(isSelected ? palette.ink : Color.clear)
                                .frame(height: 1)
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private func indexRow(for key: SignalKey) -> some View {
        let values = seriesProvider(key, window)
        let currentReading = summary?.signals[key]
        let formatted: String = {
            guard let r = currentReading else { return "—" }
            return EditorialMath.formatSignal(r.value, key: key)
        }()

        return HStack(spacing: 10) {
            Text(key.title)
                .font(EditorialType.tableTitle)
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(formatted)
                .font(EditorialType.dataMono)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .frame(width: 72, alignment: .trailing)

            EditorialSparkline(values: values, color: sparkColor(for: key), lineWidth: 1.4)
                .frame(width: 60, height: 18)
        }
        .padding(.vertical, 11)
    }

    private var recentDaysSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorialKicker(text: "Recent Entries · Tap to jump")

            if recentSummaries.isEmpty {
                Text("No historical days available yet.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    EditorialRule()
                    ForEach(recentSummaries) { day in
                        let isActive = day.dayKey == summary?.dayKey
                        Button {
                            onSelectDay(day.dayKey)
                        } label: {
                            HStack(spacing: 8) {
                                Text(String(day.dayKey.suffix(5)))
                                    .font(EditorialType.micro)
                                    .monospacedDigit()
                                    .foregroundStyle(isActive ? palette.ink : palette.mutedInk)
                                    .frame(width: 48, alignment: .leading)

                                Text(day.weekdayLabel)
                                    .font(EditorialType.micro)
                                    .foregroundStyle(isActive ? palette.ink : palette.mutedInk)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                Text(day.signals[.hrv].map { "\($0.formattedValue)ms" } ?? "—")
                                    .font(EditorialType.micro)
                                    .monospacedDigit()
                                    .foregroundStyle(isActive ? palette.ink : palette.mutedInk)
                                    .frame(width: 52, alignment: .trailing)

                                Text(day.recoveryPct.map { "\($0)%" } ?? "—")
                                    .font(EditorialType.micro)
                                    .monospacedDigit()
                                    .foregroundStyle(recoveryColor(day.recoveryPct))
                                    .frame(width: 44, alignment: .trailing)
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 4)
                            .background(isActive ? palette.paper : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        EditorialRule()
                    }
                }
            }
        }
    }

    private func sparkColor(for key: SignalKey) -> Color {
        switch key {
        case .hrv: return palette.sage
        case .sleepDuration: return palette.slate
        case .strain: return palette.amber
        case .rhr: return palette.ink
        case .respRate, .skinTemp: return palette.mutedInk
        }
    }

    private func recoveryColor(_ pct: Int?) -> Color {
        guard let pct else { return palette.mutedInk }
        if pct >= 70 { return palette.sage }
        if pct >= 45 { return palette.amber }
        return palette.hot
    }
}
#endif
