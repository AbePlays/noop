#if os(iOS)
import SwiftUI

/// Identifies one presentation of the morning check-in sheet from Today.
struct EditorialCheckInRequest: Identifiable, Equatable {
    let id = UUID()
    let dayKey: String
    let focusedQuestion: String?
}

/// Sheet hosting the four-question morning check-in (caffeine, alcohol, late meal, stress).
/// Each question is tri-state: Yes, No, or unanswered (tap the selected answer again to clear).
/// Answers write to the canonical `noop-journal` namespace under the wake-day convention.
struct EditorialCheckInSheet: View {
    @Environment(\.editorialPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    let dayKey: String
    let focusedQuestion: String?
    let onSave: (String, Bool) async -> Void
    let onClear: (String) async -> Void

    @State private var answers: [String: Bool]
    @State private var pending: Set<String> = []

    init(
        dayKey: String,
        focusedQuestion: String?,
        initialAnswers: [String: Bool],
        onSave: @escaping (String, Bool) async -> Void,
        onClear: @escaping (String) async -> Void
    ) {
        self.dayKey = dayKey
        self.focusedQuestion = focusedQuestion
        self.onSave = onSave
        self.onClear = onClear
        _answers = State(initialValue: initialAnswers)
    }

    private var isTonightMode: Bool { focusedQuestion != nil }

    private var answeredCount: Int {
        EditorialCheckInCatalog.questions.reduce(0) { $0 + (answers[$1.question] == nil ? 0 : 1) }
    }

    private var orderedQuestions: [EditorialCheckInQuestion] {
        let all = EditorialCheckInCatalog.questions
        guard let focused = focusedQuestion,
              let match = all.first(where: { $0.question == focused }) else { return all }
        return [match] + all.filter { $0.question != focused }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    EditorialKicker(text: isTonightMode ? "Log tonight" : "Morning check-in")
                    Spacer()
                    EditorialKicker(
                        text: "\(answeredCount) of \(EditorialCheckInCatalog.questions.count) answered",
                        color: answeredCount > 0 ? palette.sage : nil
                    )
                }

                Text(isTonightMode ? "Tonight's check-in" : "Morning check-in")
                    .font(EditorialType.screenTitle)
                    .foregroundStyle(palette.ink)
                    .padding(.top, 6)

                Text(isTonightMode
                     ? "Answer ahead for tomorrow morning — it's what builds your patterns."
                     : "Log last night's habits — it's what builds your patterns.")
                    .font(EditorialType.body)
                    .lineSpacing(3)
                    .foregroundStyle(palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                EditorialRule()
                    .padding(.top, 16)

                VStack(spacing: 0) {
                    ForEach(Array(orderedQuestions.enumerated()), id: \.element.id) { idx, item in
                        questionRow(item, isFocused: item.question == focusedQuestion)
                        if idx < orderedQuestions.count - 1 {
                            EditorialRule()
                        }
                    }
                }

                EditorialRule()
                    .padding(.top, 2)

                Button {
                    dismiss()
                } label: {
                    Text(answeredCount > 0 ? "DONE · \(answeredCount) LOGGED" : "DONE")
                        .font(EditorialType.micro.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(palette.background)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(palette.sage)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .padding(.top, 18)

                Text("Tap the selected answer again to clear it.")
                    .font(EditorialType.scaleMono)
                    .foregroundStyle(palette.mutedInk)
                    .padding(.top, 10)
            }
            .padding(.horizontal, EditorialLayout.sheetInset)
            .padding(.top, EditorialLayout.sheetTopInset)
            .padding(.bottom, EditorialLayout.sheetBottomInset)
        }
        .background(palette.background)
    }

    private func questionRow(_ item: EditorialCheckInQuestion, isFocused: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.label.uppercased())
                    .font(EditorialType.kicker.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(palette.ink)
                if isFocused {
                    EditorialKicker(text: "From your pattern", color: palette.amber)
                }
                Spacer(minLength: 0)
            }

            Text(item.question)
                .font(EditorialType.body)
                .foregroundStyle(palette.mutedInk)
                .padding(.top, 4)

            HStack(spacing: 8) {
                answerChip(item: item, answer: true, title: "Yes")
                answerChip(item: item, answer: false, title: "No")
                Spacer(minLength: 0)
                if pending.contains(item.question) {
                    Text("SAVING…")
                        .font(EditorialType.scaleMono)
                        .foregroundStyle(palette.mutedInk)
                }
            }
            .padding(.top, 10)
        }
        .padding(.vertical, 16)
        .padding(.leading, isFocused ? 10 : 0)
        .overlay(alignment: .leading) {
            if isFocused {
                Rectangle()
                    .fill(palette.amber)
                    .frame(width: 2)
            }
        }
    }

    private func answerChip(item: EditorialCheckInQuestion, answer: Bool, title: String) -> some View {
        let selected = answers[item.question] == answer
        let tint: Color = answer ? palette.sage : palette.ink
        return Button {
            toggle(item: item, answer: answer)
        } label: {
            HStack(spacing: 5) {
                if selected {
                    Circle()
                        .fill(tint)
                        .frame(width: 5, height: 5)
                }
                Text(title.uppercased())
                    .font(EditorialType.micro.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(selected ? tint : palette.mutedInk)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(selected ? tint.opacity(0.10) : palette.paper)
            .overlay {
                Rectangle()
                    .stroke(selected ? tint : palette.rule, lineWidth: selected ? 1.5 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(pending.contains(item.question))
        .accessibilityLabel(Text("\(item.label): \(title)"))
        .accessibilityValue(Text(selected ? "Selected" : "Not selected"))
    }

    private func toggle(item: EditorialCheckInQuestion, answer: Bool) {
        guard !pending.contains(item.question) else { return }
        let wasSelected = answers[item.question] == answer
        if wasSelected {
            answers.removeValue(forKey: item.question)
        } else {
            answers[item.question] = answer
        }
        pending.insert(item.question)
        let question = item.question
        Task { @MainActor in
            if wasSelected {
                await onClear(question)
            } else {
                await onSave(question, answer)
            }
            pending.remove(question)
        }
    }
}
#endif
