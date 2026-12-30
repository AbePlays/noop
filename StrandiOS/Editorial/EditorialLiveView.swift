#if os(iOS)
import SwiftUI
import StrandDesign

/// Editorial live-HR console. It owns one balanced realtime-stream request while visible.
struct EditorialLiveView: View {
    @Environment(\.editorialPalette) private var palette
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var live: LiveState

    let onOpenDevices: () -> Void

    private var activeIsWhoop: Bool {
        LiveConsoleReadout.activeIsWhoop(
            devices: model.deviceRegistry?.devices ?? [],
            activeId: model.deviceRegistry?.activeDeviceId
        )
    }

    private var activeWhoopConnection: Bool {
        activeIsWhoop && live.connected && live.bonded
    }

    private var isStreaming: Bool {
        live.connected && (activeWhoopConnection || live.streamingLiveHR)
    }

    private var statusText: String {
        guard live.connected else { return "DEVICE OFFLINE" }
        if activeIsWhoop, !live.bonded { return "CONNECTED · PAIRING INCOMPLETE" }
        if isStreaming, live.heartRate != nil { return "LIVE · RECEIVING HEART RATE" }
        if isStreaming { return "CONNECTED · WAITING FOR READING" }
        return "CONNECTED"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                EditorialRule(strong: true)
                heartRateReadout
                EditorialRule()
                rrSection
                EditorialRule()
                connectionSection
            }
            .padding(.vertical, 16)
        }
        .background(palette.background)
        .onAppear(perform: refreshLiveSession)
        .onDisappear { model.stopRealtimeHR() }
        .onChangeCompat(of: live.bonded) { _ in reconnectLiveSession() }
        .onChangeCompat(of: live.connected) { _ in reconnectLiveSession() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            EditorialKicker(text: "Live · Body")
            Text("Right now.")
                .font(EditorialType.screenTitle)
                .foregroundStyle(palette.ink)
            Text("Current heart rate and beat-to-beat intervals from your active device.")
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.bottom, 15)
    }

    private var heartRateReadout: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Circle()
                    .fill(isStreaming ? palette.sage : palette.mutedInk.opacity(0.55))
                    .frame(width: 6, height: 6)
                EditorialKicker(text: statusText)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(live.connected ? live.heartRate.map { String($0) } ?? "—" : "—")
                    .font(.system(size: 76, weight: .regular, design: .serif))
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                    .contentTransition(.numericText())
                Text("bpm")
                    .font(EditorialType.sleepHeroUnit)
                    .foregroundStyle(palette.mutedInk)
                Spacer()
            }

            Text("A live reading, not a daily average.")
                .font(EditorialType.scaleMono)
                .foregroundStyle(palette.mutedInk)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.paper)
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 14)
    }

    private var rrSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                EditorialKicker(text: "Beat-to-beat")
                Spacer()
                Text(live.rrRecent.last.map { "\($0) ms" } ?? "—")
                    .font(EditorialType.dataMono)
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
            }

            Text("Recent R–R intervals · milliseconds between detected beats")
                .font(EditorialType.scaleMono)
                .foregroundStyle(palette.mutedInk)

            if live.rrRecent.count >= 2 {
                EditorialSparkline(
                    values: live.rrRecent.suffix(36).map { Double($0) },
                    color: palette.slate,
                    lineWidth: 1.5
                )
                .frame(height: 42)
                .accessibilityLabel("Recent beat-to-beat interval trend")
            } else {
                Text("Waiting for interval data.")
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.vertical, 10)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 14)
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            EditorialKicker(text: "Device")
            Text(connectionDetail)
                .font(EditorialType.caption)
                .foregroundStyle(palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: onOpenDevices) {
                HStack(spacing: 6) {
                    Text("MANAGE DEVICES")
                        .font(EditorialType.scaleMono.weight(.medium))
                        .tracking(0.4)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8, weight: .semibold))
                }
                .foregroundStyle(palette.ink)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 14)
    }

    private var connectionDetail: String {
        guard live.connected else {
            return "Connect your device to see live heart rate and beat intervals."
        }
        if activeIsWhoop, !live.encryptedBond {
            return "Heart-rate streaming may work before pairing is complete. Finish pairing in Devices to enable the full connection."
        }
        if live.heartRate == nil {
            return "The device is connected. Keep it on your wrist and wait for a fresh reading."
        }
        return "Live data comes from your active wearable and updates as readings arrive."
    }

    private func refreshLiveSession() {
        guard activeWhoopConnection else { return }
        model.startRealtimeHR()
    }

    private func reconnectLiveSession() {
        guard activeWhoopConnection else { return }
        model.rearmRealtimeIfWanted()
    }
}
#endif
