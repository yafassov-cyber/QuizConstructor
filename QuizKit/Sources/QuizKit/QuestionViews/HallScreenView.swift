#if canImport(SwiftUI) && canImport(AVFoundation)
import SwiftUI

/// Экран зала 16:9. Вёрстка рассчитана на холст 1920×1080 и масштабируется под любой экран.
public struct HallScreenView: View {
    let state: HallState
    let media: HallMediaContext

    public init(state: HallState, media: HallMediaContext = HallMediaContext()) {
        self.state = state
        self.media = media
    }

    public var body: some View {
        HallCanvas {
            switch state {
            case .waiting(let title, let subtitle):
                HallWaitingScreen(title: title, subtitle: subtitle)
            case .question(let presentation):
                QuestionScreen(presentation: presentation, media: media)
            case .leaderboard(let leaderboard):
                LeaderboardScreen(leaderboard: leaderboard)
            }
        }
        .background(QZColor.background)
        .preferredColorScheme(.dark)
    }
}

/// Холст фиксированного размера, вписанный в доступную область с сохранением пропорций.
public struct HallCanvas<Content: View>: View {
    public static var size: CGSize { CGSize(width: 1920, height: 1080) }
    @ViewBuilder var content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / Self.size.width, proxy.size.height / Self.size.height)
            content
                .frame(width: Self.size.width, height: Self.size.height)
                .scaleEffect(scale, anchor: .center)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .clipped()
    }
}

/// Ожидание: название квиза и подпись.
struct HallWaitingScreen: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 40) {
            HStack(spacing: 14) {
                ForEach(QuestionType.allCases) { type in
                    RoundedRectangle(cornerRadius: 4).fill(type.accent).frame(width: 64, height: 8)
                }
            }
            Text(verbatim: title)
                .font(QZFont.display(96))
                .foregroundStyle(QZColor.text)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.5)
            Text(verbatim: subtitle)
                .qzLabelStyle(size: 32)
        }
        .padding(120)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Таблица результатов.
struct LeaderboardScreen: View {
    let leaderboard: LeaderboardPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 48) {
            Text(verbatim: leaderboard.title).qzLabelStyle(size: 28, color: QZColor.accent)
            VStack(spacing: 18) {
                ForEach(Array(leaderboard.rows.prefix(10).enumerated()), id: \.element.id) { place, row in
                    HStack(spacing: 32) {
                        Text(verbatim: "\(place + 1)")
                            .font(QZFont.mono(40, medium: true))
                            .foregroundStyle(place == 0 ? QZColor.accent : QZColor.textMuted)
                            .frame(width: 80, alignment: .leading)
                        Text(verbatim: row.name)
                            .font(QZFont.display(48))
                            .foregroundStyle(QZColor.text)
                            .lineLimit(1)
                        Spacer()
                        Text(verbatim: row.scoreText)
                            .font(QZFont.mono(56, medium: true))
                            .foregroundStyle(place == 0 ? QZColor.accent : QZColor.text)
                    }
                    .padding(.horizontal, 40)
                    .frame(height: 104)
                    .background(place == 0 ? QZColor.accent.opacity(0.10) : QZColor.surface,
                                in: RoundedRectangle(cornerRadius: QZRadius.panel))
                    .overlay {
                        RoundedRectangle(cornerRadius: QZRadius.panel)
                            .strokeBorder(place == 0 ? QZColor.accent : QZColor.line, lineWidth: place == 0 ? 2 : 1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(96)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#Preview("Экран зала — ожидание") {
    HallScreenView(state: .waiting(title: "Фильмы · Сериалы 2000-х", subtitle: "Скоро начнём"))
        .frame(width: 960, height: 540)
}

#Preview("Экран зала — итоги") {
    HallScreenView(state: .leaderboard(LeaderboardPresentation(
        title: "Итоги игры",
        rows: [TeamScore(name: "Синие", score: 14), TeamScore(name: "Красные", score: 11.5), TeamScore(name: "Зелёные", score: 9)],
        isFinal: true)))
        .frame(width: 960, height: 540)
}
#endif
