#if canImport(SwiftUI) && canImport(AVFoundation)
import SwiftUI

/// Общая рамка экрана вопроса: верхняя строка, контент, полоса прогресса.
struct QuestionFrame<Content: View>: View {
    let presentation: QuestionPresentation
    @ViewBuilder var content: Content

    private var accent: Color { presentation.type.accent }

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 80)
                .padding(.top, 56)
                .padding(.bottom, 40)
            content
                .padding(.horizontal, 80)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if let fact = presentation.reveal?.fact {
                Text(verbatim: fact)
                    .font(QZFont.body(30))
                    .foregroundStyle(QZColor.textMuted)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 80)
                    .padding(.bottom, 32)
            }
            progressBar
        }
    }

    private var topBar: some View {
        HStack(spacing: 28) {
            Text(verbatim: presentation.counterText).qzLabelStyle(size: 26, color: QZColor.text)
            HStack(spacing: 10) {
                Circle().fill(accent).frame(width: 12, height: 12)
                Text(verbatim: presentation.type.title).qzLabelStyle(size: 22, color: accent)
            }
            .padding(.horizontal, 20)
            .frame(height: 48)
            .background(accent.opacity(0.10), in: Capsule())
            .overlay { Capsule().strokeBorder(accent, lineWidth: 1.5) }
            DifficultyIndicator(presentation.difficulty, color: accent)
                .scaleEffect(2.2)
                .frame(width: 40)
            Spacer()
            timer
        }
    }

    @ViewBuilder
    private var timer: some View {
        if presentation.reveal != nil {
            Text("Ответ").qzLabelStyle(size: 26, color: accent)
        } else if presentation.isTimeUp {
            Text("Время вышло").qzLabelStyle(size: 26, color: QZColor.warning)
        } else if let text = presentation.timerText {
            HStack(spacing: 12) {
                if presentation.isPaused {
                    Image(systemName: "pause.fill").font(.system(size: 26)).foregroundStyle(QZColor.textMuted)
                }
                Text(verbatim: text)
                    .font(QZFont.mono(44, medium: true))
                    .foregroundStyle((presentation.remaining ?? 99) <= 5 ? QZColor.warning : QZColor.text)
                    .contentTransition(.numericText(countsDown: true))
            }
        }
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(QZColor.line)
                Rectangle().fill(accent).frame(width: proxy.size.width * presentation.progress)
            }
        }
        .frame(height: 4)
    }
}

/// Заголовок вопроса — Unbounded.
struct QuestionTitle: View {
    let text: String
    var size: CGFloat = 56

    var body: some View {
        Text(verbatim: text)
            .font(QZFont.display(size))
            .foregroundStyle(QZColor.text)
            .lineLimit(4)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Вариант ответа: буква + текст. Правильный после показа — рамка 2 pt и фон акцента 10%.
struct AnswerOptionView: View {
    let index: Int
    let text: String
    let accent: Color
    let reveal: QuestionPresentation.Reveal?
    var height: CGFloat = 96

    private var isCorrect: Bool { reveal?.correctIndex == index }
    private var isDimmed: Bool { reveal != nil && !isCorrect }

    var body: some View {
        HStack(spacing: 24) {
            Text(verbatim: GameQuestion.letters[min(index, 3)])
                .font(QZFont.mono(32, medium: true))
                .foregroundStyle(isCorrect ? accent : QZColor.textMuted)
                .frame(width: 40)
            Text(verbatim: text)
                .font(QZFont.body(34, medium: true))
                .foregroundStyle(QZColor.text)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if isCorrect {
                Image(systemName: "checkmark").font(.system(size: 30, weight: .bold)).foregroundStyle(accent)
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .background(isCorrect ? accent.opacity(0.10) : QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.card))
        .overlay {
            RoundedRectangle(cornerRadius: QZRadius.card)
                .strokeBorder(isCorrect ? accent : QZColor.line, lineWidth: isCorrect ? 2 : 1)
        }
        .opacity(isDimmed ? 0.45 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCorrect ? .isSelected : [])
    }
}

/// Картинка вопроса или заглушка, если файл не прикреплён.
struct MediaImageView: View {
    let ref: MediaRef?
    let type: QuestionType
    let media: HallMediaContext
    var contentMode: ContentMode = .fit

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: QZRadius.card).fill(QZColor.panel)
            if let ref, let image = media.image(ref.id) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Image(systemName: type.symbol)
                    .font(.system(size: 72, weight: .light))
                    .foregroundStyle(QZColor.lineMuted)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: QZRadius.card))
        .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(QZColor.line, lineWidth: 1) }
    }
}
#endif
