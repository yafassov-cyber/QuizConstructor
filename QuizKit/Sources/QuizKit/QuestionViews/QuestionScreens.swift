#if canImport(SwiftUI) && canImport(AVFoundation)
import SwiftUI

/// Экран вопроса: выбирает компоновку по типу.
public struct QuestionScreen: View {
    let presentation: QuestionPresentation
    let media: HallMediaContext

    public init(presentation: QuestionPresentation, media: HallMediaContext) {
        self.presentation = presentation
        self.media = media
    }

    public var body: some View {
        QuestionFrame(presentation: presentation) {
            switch presentation.type {
            case .fourImages: FourImagesLayout(p: presentation, media: media)
            case .imageChoice: ImageChoiceLayout(p: presentation, media: media)
            case .imageInput: ImageInputLayout(p: presentation, media: media)
            case .audioChoice: AudioChoiceLayout(p: presentation, media: media)
            case .videoChoice: VideoChoiceLayout(p: presentation, media: media)
            }
        }
    }
}

// MARK: - 01 Четыре картинки

/// Сетка 4×1 с подписями A–D (экран зала всегда 16:9).
struct FourImagesLayout: View {
    let p: QuestionPresentation
    let media: HallMediaContext

    var body: some View {
        VStack(alignment: .leading, spacing: 48) {
            QuestionTitle(text: p.prompt)
            HStack(spacing: 28) {
                ForEach(0..<4, id: \.self) { slot in
                    let isCorrect = p.reveal?.correctIndex == slot
                    VStack(spacing: 18) {
                        MediaImageView(ref: p.media(inSlot: slot), type: p.type, media: media, contentMode: .fill)
                            .aspectRatio(1, contentMode: .fit)
                            .overlay {
                                RoundedRectangle(cornerRadius: QZRadius.card)
                                    .strokeBorder(isCorrect ? p.type.accent : .clear, lineWidth: 4)
                            }
                        HStack(spacing: 12) {
                            Text(verbatim: GameQuestion.letters[slot])
                                .font(QZFont.mono(36, medium: true))
                                .foregroundStyle(isCorrect ? QZColor.onAccent : QZColor.text)
                                .frame(width: 64, height: 64)
                                .background(isCorrect ? p.type.accent : QZColor.surface, in: Circle())
                                .overlay { Circle().strokeBorder(isCorrect ? .clear : QZColor.line, lineWidth: 1) }
                        }
                    }
                    .opacity(p.reveal != nil && !isCorrect ? 0.45 : 1)
                }
            }
        }
    }
}

// MARK: - 02 Картинка + 4 ответа

struct ImageChoiceLayout: View {
    let p: QuestionPresentation
    let media: HallMediaContext

    var body: some View {
        HStack(alignment: .top, spacing: 56) {
            MediaImageView(ref: p.media(inSlot: 0), type: p.type, media: media)
                .frame(width: 900)
                .frame(maxHeight: .infinity)
                .padding(.bottom, 48)
            VStack(alignment: .leading, spacing: 24) {
                QuestionTitle(text: p.prompt, size: 48)
                    .padding(.bottom, 16)
                ForEach(Array(p.options.prefix(4).enumerated()), id: \.offset) { index, option in
                    AnswerOptionView(index: index, text: option, accent: p.type.accent, reveal: p.reveal, height: 104)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 03 Картинка + ввод ответа

/// На экране зала поля ввода нет: только «Ответы принимаются», после показа — правильный ответ.
struct ImageInputLayout: View {
    let p: QuestionPresentation
    let media: HallMediaContext

    var body: some View {
        HStack(alignment: .top, spacing: 56) {
            MediaImageView(ref: p.media(inSlot: 0), type: p.type, media: media)
                .frame(width: 900)
                .frame(maxHeight: .infinity)
                .padding(.bottom, 48)
            VStack(alignment: .leading, spacing: 32) {
                QuestionTitle(text: p.prompt, size: 52)
                Text("Ответ вводится текстом")
                    .font(QZFont.body(30))
                    .foregroundStyle(QZColor.textMuted)
                if let answer = p.reveal?.acceptedAnswer {
                    HStack(spacing: 20) {
                        Image(systemName: "checkmark").font(.system(size: 34, weight: .bold))
                        Text(verbatim: answer).font(QZFont.display(48)).lineLimit(2).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(p.type.accent)
                    .padding(.horizontal, 36)
                    .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
                    .background(p.type.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: QZRadius.card))
                    .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(p.type.accent, lineWidth: 2) }
                } else {
                    HStack(spacing: 16) {
                        Image(systemName: "keyboard").font(.system(size: 32))
                        Text(p.isTimeUp ? "Приём ответов закрыт" : "Ответы принимаются")
                            .qzLabelStyle(size: 28, color: QZColor.text)
                    }
                    .foregroundStyle(QZColor.textMuted)
                    .padding(.horizontal, 36)
                    .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
                    .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.card))
                    .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(QZColor.line, lineWidth: 1) }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 04 Аудио + 4 ответа

struct AudioChoiceLayout: View {
    let p: QuestionPresentation
    let media: HallMediaContext

    var body: some View {
        VStack(alignment: .leading, spacing: 44) {
            QuestionTitle(text: p.prompt)
            AudioPlayerStrip(p: p, media: media)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 28), GridItem(.flexible(), spacing: 28)], spacing: 24) {
                ForEach(Array(p.options.prefix(4).enumerated()), id: \.offset) { index, option in
                    AnswerOptionView(index: index, text: option, accent: p.type.accent, reveal: p.reveal, height: 112)
                }
            }
        }
    }
}

/// Плеер: круглая кнопка, волна из столбиков, время. Воспроизведением управляет ведущий.
struct AudioPlayerStrip: View {
    let p: QuestionPresentation
    let media: HallMediaContext
    private static let barCount = 64

    var body: some View {
        let accent = p.type.accent
        let hasFile = p.media(inSlot: 0) != nil
        let length = media.clipLength > 0 ? media.clipLength : (p.media(inSlot: 0)?.clip?.length ?? 0)
        HStack(spacing: 36) {
            ZStack {
                Circle().fill(accent)
                Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(QZColor.onAccent)
                    .offset(x: media.isPlaying ? 0 : 4)
            }
            .frame(width: 120, height: 120)
            .opacity(hasFile ? 1 : 0.4)

            HStack(alignment: .center, spacing: 6) {
                ForEach(0..<Self.barCount, id: \.self) { bar in
                    let played = Double(bar) / Double(Self.barCount) < media.playbackProgress
                    RoundedRectangle(cornerRadius: 3)
                        .fill(played ? accent : QZColor.lineMuted)
                        .frame(width: 10, height: Self.height(bar, seed: p.questionID))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(verbatim: hasFile ? "\(ClipRange.clock(media.elapsed)) / \(ClipRange.clock(length))" : "Без аудио")
                .font(QZFont.mono(34, medium: true))
                .foregroundStyle(QZColor.text)
        }
        .padding(32)
        .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.panel))
        .overlay { RoundedRectangle(cornerRadius: QZRadius.panel).strokeBorder(QZColor.line, lineWidth: 1) }
    }

    /// Стабильная «волна» для вопроса: высоты зависят от id, а не от случайности при каждой перерисовке.
    static func height(_ bar: Int, seed: UUID) -> CGFloat {
        let bytes = withUnsafeBytes(of: seed.uuid) { Array($0) }
        let a = Double(bytes[bar % 16]) / 255
        let wave = (sin(Double(bar) * 0.45) + 1) / 2
        return 24 + CGFloat((a * 0.6 + wave * 0.4) * 76)
    }
}

// MARK: - 05 Видео + 4 ответа

struct VideoChoiceLayout: View {
    let p: QuestionPresentation
    let media: HallMediaContext

    var body: some View {
        HStack(alignment: .top, spacing: 56) {
            VStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: QZRadius.card).fill(Color.black)
                    if p.media(inSlot: 0) != nil, let player = media.player {
                        PlayerSurface(player: player)
                    } else {
                        Image(systemName: p.type.symbol).font(.system(size: 72, weight: .light)).foregroundStyle(QZColor.lineMuted)
                    }
                    if !media.isPlaying && p.media(inSlot: 0) != nil {
                        Circle().fill(p.type.accent).frame(width: 120, height: 120)
                            .overlay {
                                Image(systemName: "play.fill").font(.system(size: 44, weight: .bold))
                                    .foregroundStyle(QZColor.onAccent).offset(x: 4)
                            }
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: QZRadius.card))
                .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(QZColor.line, lineWidth: 1) }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(QZColor.lineMuted)
                        Capsule().fill(p.type.accent).frame(width: proxy.size.width * media.playbackProgress)
                    }
                }
                .frame(height: 8)
            }
            .frame(width: 960)

            VStack(alignment: .leading, spacing: 22) {
                QuestionTitle(text: p.prompt, size: 44)
                    .padding(.bottom, 12)
                ForEach(Array(p.options.prefix(4).enumerated()), id: \.offset) { index, option in
                    AnswerOptionView(index: index, text: option, accent: p.type.accent, reveal: p.reveal, height: 96)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Previews

private func samplePresentation(_ type: QuestionType, revealed: Bool = false) -> QuestionPresentation {
    QuestionPresentation(
        questionID: UUID(), index: 6, total: 30, type: type, difficulty: .medium,
        prompt: type == .imageInput ? "Назовите фамилию этого врача" : "Из какого сериала этот кадр?",
        options: type.isChoice ? ["Доктор Хаус", "Клиника", "Скорая помощь", "Анатомия страсти"] : [],
        media: [], remaining: revealed ? nil : 18, timerDuration: 30, isPaused: false,
        reveal: revealed ? .init(correctIndex: 1, acceptedAnswer: "Хаус", fact: "«Клиника» выходила с 2001 по 2010 год.") : nil
    )
}

#Preview("01 Четыре картинки") {
    HallScreenView(state: .question(samplePresentation(.fourImages))).frame(width: 960, height: 540)
}
#Preview("02 Картинка + 4 ответа") {
    HallScreenView(state: .question(samplePresentation(.imageChoice))).frame(width: 960, height: 540)
}
#Preview("02 — ответ показан") {
    HallScreenView(state: .question(samplePresentation(.imageChoice, revealed: true))).frame(width: 960, height: 540)
}
#Preview("03 Картинка + ввод") {
    HallScreenView(state: .question(samplePresentation(.imageInput))).frame(width: 960, height: 540)
}
#Preview("04 Аудио + 4 ответа") {
    HallScreenView(state: .question(samplePresentation(.audioChoice)),
                   media: HallMediaContext(isPlaying: true, elapsed: 12, clipLength: 30))
        .frame(width: 960, height: 540)
}
#Preview("05 Видео + 4 ответа") {
    HallScreenView(state: .question(samplePresentation(.videoChoice))).frame(width: 960, height: 540)
}
#endif
