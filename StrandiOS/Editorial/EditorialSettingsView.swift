#if os(iOS)
import SwiftUI

/// Minimal Editorial × Swiss settings sheet.
/// Houses the dummy-data preview toggle, appearance switcher, and clean links to upstream
/// pairing / live HR / advanced settings without cluttering the main five tabs.
struct EditorialSettingsView: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var systemColorScheme

    @Binding var demoDataEnabled: Bool
    @Binding var appearanceRaw: String
    /// Live-HR Lock Screen / Dynamic Island banner. Off by default in Editorial; classic NOOP's own
    /// Settings switch is independent so the two shells never leak into each other.
    @AppStorage(UnitPrefs.editorialLiveActivityKey) private var liveActivityEnabled = false
    @AppStorage(PuffinExperiment.autoDetectWorkoutsKey) private var autoDetectWorkoutsEnabled = false
    let onOpenDevices: () -> Void
    let onOpenLive: () -> Void
    let onOpenUpstreamSettings: () -> Void
    let onSwitchToClassic: () -> Void

    private var appearance: EditorialAppearance {
        EditorialAppearance(rawValue: appearanceRaw) ?? .system
    }

    private var tone: EditorialTone {
        appearance.resolvedTone(systemScheme: systemColorScheme)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sectionHeader("Preview")
                    EditorialRule()
                    demoToggleRow
                    EditorialRule()

                    sectionHeader("Appearance")
                        .padding(.top, EditorialLayout.sectionGroupGap)
                    EditorialRule()
                    appearanceRow
                    EditorialRule()

                    sectionHeader("Lock Screen")
                        .padding(.top, EditorialLayout.sectionGroupGap)
                    EditorialRule()
                    liveActivityToggleRow
                    EditorialRule()

                    sectionHeader("Workouts")
                        .padding(.top, EditorialLayout.sectionGroupGap)
                    EditorialRule()
                    autoDetectToggleRow
                    EditorialRule()

                    sectionHeader("Strap & App")
                        .padding(.top, EditorialLayout.sectionGroupGap)
                    EditorialRule()
                    linkRow(title: "Devices & pairing", subtitle: "WHOOP 4.0 bond & management", action: {
                        dismiss()
                        onOpenDevices()
                    })
                    EditorialRule()
                    linkRow(title: "Live heart rate", subtitle: "Real-time stream & R-R console", action: {
                        dismiss()
                        onOpenLive()
                    })
                    EditorialRule()
                    linkRow(title: "Advanced NOOP settings", subtitle: "Apple Health, units, backups, alarms", action: {
                        dismiss()
                        onOpenUpstreamSettings()
                    })
                    EditorialRule()
                    linkRow(title: "Switch to Classic NOOP UI", subtitle: "Temporarily use upstream tabs", accent: palette.mutedInk, action: {
                        dismiss()
                        onSwitchToClassic()
                    })
                    EditorialRule()

                    VStack(alignment: .leading, spacing: 4) {
                        EditorialKicker(text: "Editorial × Swiss · branch editorial-ui")
                        Text("Built directly on NOOP’s Bluetooth, analytics, and local SQLite layers.")
                            .font(EditorialType.caption)
                            .foregroundStyle(palette.mutedInk)
                    }
                    .padding(.horizontal, EditorialLayout.horizontalInset)
                    .padding(.top, EditorialLayout.sectionGroupGap)
                    .padding(.bottom, 32)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("SETTINGS")
                        .font(EditorialType.micro)
                        .tracking(1.0)
                        .foregroundStyle(palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(EditorialType.caption.weight(.medium))
                        .foregroundStyle(palette.sage)
                }
            }
        }
        .preferredColorScheme(appearance.colorScheme)
    }

    private func sectionHeader(_ text: String) -> some View {
        EditorialSectionHeading(title: text)
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, 12)
    }

    private var demoToggleRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $demoDataEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Use dummy data")
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Text("Preview all 5 tabs with 30 days of sample WHOOP 4.0 data.")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .tint(palette.sage)

            if demoDataEnabled {
                Text("Demo mode is active — changes in Log stay in memory and never touch your SQLite database.")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.amber)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
        .background(demoDataEnabled ? palette.paper : Color.clear)
    }

    private var liveActivityToggleRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $liveActivityEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Live heart rate banner")
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Text("Show live BPM on the Lock Screen and Dynamic Island. Off by default — you can also swipe a banner away on the Lock Screen.")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .tint(palette.sage)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private var autoDetectToggleRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $autoDetectWorkoutsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Auto-detect workouts")
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Text("Scans the last 2 days for sustained elevated HR (≥ 12 min) and suggests saving it. Never saves automatically.")
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .tint(palette.sage)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private var appearanceRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Theme")
                    .font(EditorialType.rowTitle)
                    .foregroundStyle(palette.ink)
                Text(appearanceSubtitle)
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
            }
            Spacer(minLength: 8)
            HStack(spacing: EditorialLayout.choiceSpacing) {
                ForEach(EditorialAppearance.allCases) { option in
                    let selected = appearance == option
                    EditorialChoiceButton(title: option.label, isSelected: selected) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            appearanceRaw = option.rawValue
                        }
                    }
                }
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, EditorialLayout.sectionVerticalInset)
    }

    private var appearanceSubtitle: String {
        switch appearance {
        case .system:
            return "Follows iOS — currently \(tone == .nightInk ? "dark" : "light")"
        case .light:
            return "Warm paper & espresso ink"
        case .dark:
            return "OLED dark slate & ivory ink"
        }
    }

    private func linkRow(
        title: String,
        subtitle: String,
        accent: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(accent ?? palette.ink)
                    Text(subtitle)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.mutedInk.opacity(0.6))
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.vertical, EditorialLayout.rowVerticalInset)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
