import SwiftUI
import QuizKit

/// Текст вопроса и ответы: правильный вариант выделен акцентом,
/// для «ввода ответа» — список допустимых ответов.
struct QuestionContent: View {
    let draft: QuestionDraft

    private var accent: Color { draft.type.accent }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: draft.prompt)
                .font(QZFont.body(17, medium: true))
                .foregroundStyle(QZColor.text)
                .fixedSize(horizontal: false, vertical: true)

            if draft.type.isChoice {
                ForEach(Array(draft.options.enumerated()), id: \.offset) { index, option in
                    optionRow(index: index, text: option, isCorrect: index == draft.correctIndex)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Принимаются ответы").qzLabelStyle()
                    FlowText(items: draft.acceptedAnswers, accent: accent)
                }
            }

            if let fact = draft.fact {
                Text(verbatim: fact)
                    .font(QZFont.body(14))
                    .foregroundStyle(QZColor.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func optionRow(index: Int, text: String, isCorrect: Bool) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: MediaSection.letters[min(index, 3)])
                .font(QZFont.mono(12, medium: true))
                .foregroundStyle(isCorrect ? accent : QZColor.textMuted)
            Text(verbatim: text).font(QZFont.body(15)).foregroundStyle(QZColor.text)
            Spacer(minLength: 0)
            if isCorrect {
                Image(systemName: "checkmark")
                    .foregroundStyle(accent)
                    .accessibilityLabel(Text("Правильный ответ"))
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(isCorrect ? accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: QZRadius.control))
        .overlay {
            RoundedRectangle(cornerRadius: QZRadius.control)
                .strokeBorder(isCorrect ? accent : QZColor.line, lineWidth: isCorrect ? 2 : 1)
        }
    }
}

/// Строки-«таблетки» с переносом.
private struct FlowText: View {
    let items: [String]
    let accent: Color

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { pills }
            VStack(alignment: .leading, spacing: 6) { pills }
        }
    }

    private var pills: some View {
        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
            Text(verbatim: item)
                .font(QZFont.body(14, medium: index == 0))
                .foregroundStyle(index == 0 ? accent : QZColor.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(index == 0 ? accent.opacity(0.10) : QZColor.background, in: Capsule())
                .overlay { Capsule().strokeBorder(index == 0 ? accent : QZColor.line, lineWidth: 1) }
        }
    }
}
