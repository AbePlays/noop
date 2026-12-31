#if os(iOS)
import SwiftUI

/// Tab 3 — Timeline Journal.
/// Turns the day into one calm chronological log (sleep → baseline → workouts → habits & notes),
/// writing quick tags and custom entries directly into NOOP's native `noop-journal` SQLite table.
struct LogTimelineView: View {
    @Environment(\.editorialPalette) private var palette
    let summary: DaySummary?
    let events: [TimelineEvent]
    let canStepBack: Bool
    let canStepForward: Bool
    let onStepDay: (Int) -> Void
    let onAddNote: (String) async -> Void
    let onDeleteJournal: (String) async -> Void
    let onOpenSleep: (String) -> Void
    let onRefresh: () async -> Void

    @State private var draftNote = ""
    @FocusState private var inputFocused: Bool

    private let quickTags = [
        "Did you have caffeine late in the day?",
        "Did you drink any alcohol?",
        "Did you eat close to bedtime?",
        "Did you feel stressed?",
        "Did you use a sauna?",
        "Played Football"
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            EditorialRule()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if events.isEmpty {
                        Text("No timeline events recorded for this day yet. Log a habit or note below.")
                            .font(EditorialType.body)
                            .foregroundStyle(palette.mutedInk)
                            .padding(.horizontal, EditorialLayout.horizontalInset)
                            .padding(.vertical, 36)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(events.enumerated()), id: \.element.id) { idx, event in
                                eventRow(event, isLast: idx == events.count - 1)
                            }
                        }
                        .padding(.horizontal, EditorialLayout.horizontalInset)
                        .padding(.vertical, 18)
                    }
                }
            }
            .refreshable {
                await onRefresh()
            }

            composer
        }
        .background(palette.background)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    EditorialKicker(text: summary?.shortDateLabel ?? "Journal")
                    Text(summary?.weekdayLabel ?? "Today")
                        .font(EditorialType.screenTitle)
                        .foregroundStyle(palette.ink)
                }
                Spacer()
                dayStepper
            }

            if let summary {
                let rec = summary.recoveryPct.map { "REC \($0)" } ?? "REC —"
                let str = summary.strainDisplay.map { String(format: "STR %.1f", $0) } ?? "STR —"
                Text("\(rec) · \(str)")
                    .font(EditorialType.micro)
                    .monospacedDigit()
                    .foregroundStyle(palette.sage)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, EditorialLayout.horizontalInset)
        .padding(.vertical, 16)
    }

    private var dayStepper: some View {
        HStack(spacing: 10) {
            Button { onStepDay(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(canStepBack ? palette.ink : palette.mutedInk.opacity(0.35))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canStepBack)
            .accessibilityLabel("Previous day")

            Button { onStepDay(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(canStepForward ? palette.ink : palette.mutedInk.opacity(0.35))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canStepForward)
            .accessibilityLabel("Next day")
        }
    }

    private func eventRow(_ event: TimelineEvent, isLast: Bool) -> some View {
        Group {
            if event.kind == .sleep {
                Button {
                    onOpenSleep(summary?.dayKey ?? "")
                } label: {
                    eventRowContent(event, isLast: isLast)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the Sleep tab for this night")
            } else {
                eventRowContent(event, isLast: isLast)
            }
        }
    }

    private func eventRowContent(_ event: TimelineEvent, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(event.timeLabel)
                .font(EditorialType.micro)
                .monospacedDigit()
                .foregroundStyle(palette.mutedInk)
                .frame(width: 44, alignment: .trailing)
                .padding(.top, 2)

            VStack(spacing: 0) {
                Circle()
                    .fill(dotColor(for: event.kind))
                    .frame(width: 7, height: 7)
                    .padding(.top, 5)
                if !isLast {
                    Rectangle()
                        .fill(palette.rule)
                        .frame(width: 1)
                        .frame(maxHeight: .infinity)
                        .padding(.top, 4)
                }
            }
            .frame(width: 12)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(event.title)
                        .font(EditorialType.rowTitle)
                        .foregroundStyle(palette.ink)
                    Spacer()
                    if event.kind == .sleep {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.mutedInk.opacity(0.55))
                            .accessibilityHidden(true)
                    }
                    if let q = event.deletableQuestion {
                        Button {
                            Task { await onDeleteJournal(q) }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.mutedInk.opacity(0.65))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(q)")
                    }
                }

                if let sleep = event.sleepBar {
                    EditorialStageBar(slices: sleep.timelineSlices, height: 6)
                        .padding(.vertical, 2)
                }

                if !event.chips.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(Array(event.chips.enumerated()), id: \.offset) { _, chip in
                            HStack(spacing: 3) {
                                Text(chip.0)
                                    .foregroundStyle(palette.mutedInk)
                                Text(chip.1)
                                    .foregroundStyle(palette.ink)
                            }
                            .font(EditorialType.micro)
                            .monospacedDigit()
                        }
                    }
                }

                if let detail = event.detail {
                    Text(detail)
                        .font(EditorialType.caption)
                        .foregroundStyle(palette.mutedInk)
                        .lineSpacing(2.5)
                }
            }
            .padding(.bottom, isLast ? 4 : 20)
        }
        .contentShape(Rectangle())
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 9) {
            EditorialRule()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(quickTags, id: \.self) { tag in
                        Button {
                            Task { await onAddNote(tag) }
                        } label: {
                            Text("+ \(tag)")
                                .font(EditorialType.micro)
                                .foregroundStyle(palette.ink)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(palette.background)
                                .overlay {
                                    Rectangle().stroke(palette.rule, lineWidth: 1)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, EditorialLayout.horizontalInset)
            }

            HStack(spacing: 8) {
                TextField("Add habit, meal, or note…", text: $draftNote)
                    .font(EditorialType.caption)
                    .foregroundStyle(palette.ink)
                    .focused($inputFocused)
                    .submitLabel(.done)
                    .onSubmit(submitDraft)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(palette.background)
                    .overlay {
                        Rectangle().stroke(inputFocused ? palette.ink : palette.rule, lineWidth: 1)
                    }

                Button("ADD", action: submitDraft)
                    .font(EditorialType.micro)
                    .tracking(0.6)
                    .foregroundStyle(palette.background)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(palette.ink)
                    .disabled(draftNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(draftNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
            }
            .padding(.horizontal, EditorialLayout.horizontalInset)
            .padding(.bottom, 12)
        }
        .background(palette.paper)
    }

    private func submitDraft() {
        let text = draftNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draftNote = ""
        inputFocused = false
        Task { await onAddNote(text) }
    }

    private func dotColor(for kind: TimelineEvent.Kind) -> Color {
        switch kind {
        case .sleep: return palette.slate
        case .nap: return palette.amber
        case .baseline: return palette.sage
        case .workout: return palette.ink
        case .journal: return palette.amber
        }
    }
}
#endif
