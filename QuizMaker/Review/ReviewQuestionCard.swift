import SwiftUI
import QuizKit

/// Карточка вопроса на экране утверждения.
struct ReviewQuestionCard: View {
    let question: Question
    var onToggle: () -> Void
    var onEdit: () -> Void
    var onReplace: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Тап по верхней части карточки переключает выбор.
            // TODO(решение): блок медиа исключён из зоны тапа, чтобы прикрепление файлов не снимало отметку.
            VStack(alignment: .leading, spacing: 14) {
                header
                QuestionContent(draft: question.draft)
                if let source = question.sourceURL, let url = Self.url(source) {
                    Link(destination: url) {
                        Label("Источник: \(url.host() ?? source)", systemImage: "link")
                            .font(QZFont.body(13))
                    }
                    .tint(QZColor.textMuted)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onToggle)

            MediaSection(question: question)

            HStack(spacing: 10) {
                Button(action: onEdit) { Label("Редактировать", systemImage: "pencil") }
                    .buttonStyle(.qzSecondary)
                Button(action: onReplace) { Label("Заменить", systemImage: "arrow.triangle.2.circlepath") }
                    .buttonStyle(.qzSecondary)
            }
        }
        .padding(16)
        .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.card))
        .overlay {
            RoundedRectangle(cornerRadius: QZRadius.card)
                .strokeBorder(question.isApproved ? QZColor.accent : QZColor.line, lineWidth: question.isApproved ? 2 : 1)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: question.isApproved ? "checkmark.square.fill" : "square")
                    .font(.system(size: 24))
                    .foregroundStyle(question.isApproved ? QZColor.accent : QZColor.textMuted)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(question.isApproved ? "Снять отметку" : "Выбрать вопрос"))
            .accessibilityAddTraits(question.isApproved ? .isSelected : [])

            QuestionTypeTag(question.type)
            Spacer(minLength: 0)
            DifficultyIndicator(question.difficulty, color: question.type.accent)
        }
    }

    static func url(_ string: String) -> URL? {
        URL(string: string) ?? string.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
    }
}
