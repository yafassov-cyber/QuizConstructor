import SwiftUI
import SwiftData
import QuizKit

/// Пульт ведущего.
struct HostConsoleView: View {
    let session: GameSession

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    @State private var isWide = false
    @State private var confirmFinish = false
    @State private var showFullScreenHall = false
    @State private var resultSaved = false
    private let hub = HallDisplayHub.shared

    private var engine: GameEngine { session.engine }

    var body: some View {
        ScrollView {
            Group {
                if isWide {
                    HStack(alignment: .top, spacing: 20) {
                        VStack(spacing: 16) { preview; RoomPanel(session: session); displayStatus }
                            .frame(maxWidth: .infinity)
                        controls.frame(width: 380)
                    }
                } else {
                    VStack(spacing: 16) { preview; controls; RoomPanel(session: session); displayStatus }
                }
            }
            .padding(20)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { isWide = $0 }
        .navigationTitle("Пульт ведущего")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showFullScreenHall) {
            HallRootView()
                .overlay(alignment: .topTrailing) {
                    Button { showFullScreenHall = false } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 32)).foregroundStyle(QZColor.textMuted)
                    }
                    .padding(24)
                    .accessibilityLabel(Text("Закрыть экран зала"))
                }
                .statusBarHidden()
        }
        #endif
        .qzScreenBackground()
        .confirmationDialog("Завершить игру?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Завершить", role: .destructive) { session.finish() }
            Button("Продолжить игру", role: .cancel) {}
        } message: {
            Text(engine.scoringEnabled ? "Экран зала покажет итоговую таблицу." : "Экран зала покажет «Игра окончена».")
        }
        .onChange(of: engine.phase) { _, phase in
            if phase == .finished { saveResult() }
        }
        // Закрытие сессии — в GameSetupView при возврате назад: onDisappear здесь срабатывает
        // и при показе экрана зала поверх пульта.
        .onAppear { HostConsoleView.setIdleTimer(disabled: true) }
        .task { await session.openRoom() }
    }

    // MARK: - Превью экрана зала

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Экран зала").qzLabelStyle()
                Spacer()
                if let remaining = session.remainingText {
                    Label(remaining, systemImage: engine.isPaused ? "pause.fill" : "timer")
                        .font(QZFont.mono(14, medium: true))
                        .foregroundStyle(engine.isPaused ? QZColor.warning : QZColor.text)
                }
            }
            HallScreenView(state: session.hallState, media: session.mediaContext)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: QZRadius.card))
                .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(QZColor.line, lineWidth: 1) }
                .accessibilityLabel(Text("Превью экрана зала"))
            if let question = engine.currentQuestion {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "eye.slash").foregroundStyle(QZColor.textMuted)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ответ (видите только вы)").qzLabelStyle()
                        Text(verbatim: question.answerText)
                            .font(QZFont.body(16, medium: true))
                            .foregroundStyle(question.draft.type.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .qzCard(padding: 12)
            }
        }
    }

    // MARK: - Кнопки

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: phaseTitle).qzLabelStyle()
                if engine.phase == .finished {
                    Button { dismiss() } label: {
                        Label("Выйти из игры", systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.qzPrimary)
                    if resultSaved {
                        Text("Итоговая таблица сохранена.").font(QZFont.body(13)).foregroundStyle(QZColor.textMuted)
                    }
                } else {
                    Button {
                        if engine.phase == .lobby { session.start() } else { session.advance() }
                    } label: {
                        Label(engine.advanceTitle, systemImage: engine.phase == .lobby ? "play.fill" : "forward.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.qzPrimary)
                    .keyboardShortcut(.space, modifiers: [])
                }
            }

            if case .question = engine.phase, engine.settings.timer.duration != nil {
                Button {
                    session.togglePause()
                } label: {
                    Label(engine.isPaused ? "Продолжить" : "Пауза таймера",
                          systemImage: engine.isPaused ? "play" : "pause")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.qzSecondary)
            }

            if session.currentHasPlayableMedia, engine.phase != .finished {
                HStack(spacing: 10) {
                    Button {
                        session.playMedia()
                    } label: {
                        Label(session.player.isPlaying || engine.mediaCommand > 0 ? "Повторить медиа" : "Включить медиа",
                              systemImage: "play.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(QZButtonStyle(.primary, accent: engine.currentQuestion?.draft.type.accent ?? QZColor.accent))
                    if session.player.isPlaying {
                        Button {
                            session.stopMedia()
                        } label: {
                            Image(systemName: "stop.fill").frame(width: 24)
                        }
                        .buttonStyle(.qzSecondary)
                        .accessibilityLabel(Text("Остановить медиа"))
                    }
                }
            }

            if engine.scoringEnabled {
                scores
            }

            if engine.phase != .finished && engine.phase != .lobby {
                Button(role: .destructive) {
                    confirmFinish = true
                } label: {
                    Label("Завершить игру", systemImage: "flag.checkered").frame(maxWidth: .infinity)
                }
                .buttonStyle(.qzDestructive)
            }
        }
        .qzPanel()
    }

    private var scores: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Очки").qzLabelStyle()
            ForEach(engine.teams) { team in
                HStack(spacing: 10) {
                    Text(verbatim: team.name)
                        .font(QZFont.body(15, medium: true))
                        .foregroundStyle(QZColor.text)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        session.adjustScore(team: team.id, by: -1)
                    } label: {
                        Text(verbatim: "−1").font(QZFont.mono(14, medium: true)).frame(width: 44, height: 36)
                    }
                    .buttonStyle(.qzSecondary)
                    .accessibilityLabel(Text("Минус очко команде \(team.name)"))
                    Text(verbatim: team.scoreText)
                        .font(QZFont.mono(18, medium: true))
                        .foregroundStyle(QZColor.text)
                        .frame(minWidth: 36)
                        .contentTransition(.numericText())
                    Button {
                        session.adjustScore(team: team.id, by: 1)
                    } label: {
                        Text(verbatim: "+1").font(QZFont.mono(14, medium: true)).frame(width: 44, height: 36)
                    }
                    .buttonStyle(QZButtonStyle(.primary))
                    .accessibilityLabel(Text("Плюс очко команде \(team.name)"))
                }
            }
        }
    }

    // MARK: - Где показывается экран зала

    @ViewBuilder
    private var displayStatus: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Телевизор").qzLabelStyle()
            #if os(macOS)
            Text("Откройте окно «Экран зала», перетащите его на телевизор (HDMI или AirPlay) и разверните на весь экран.")
                .font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                openWindow(id: HallWindow.id)
            } label: {
                Label("Открыть экран зала", systemImage: "macwindow.on.rectangle")
            }
            .buttonStyle(.qzSecondary)
            #else
            if hub.isExternalDisplayConnected {
                Label("Экран зала показан на внешнем дисплее", systemImage: "checkmark.circle.fill")
                    .font(QZFont.body(14, medium: true))
                    .foregroundStyle(QZColor.accent)
            } else {
                Text("Подключите телевизор кабелем HDMI или через AirPlay (Повтор экрана) — экран зала появится на нём автоматически.")
                    .font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    showFullScreenHall = true
                } label: {
                    Label("Показать на этом устройстве", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(.qzSecondary)
            }
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .qzCard()
    }

    // MARK: - Внутреннее

    private var phaseTitle: String {
        switch engine.phase {
        case .lobby: "Готовы начать"
        case .question(let i): "Вопрос \(i + 1) из \(engine.total)"
        case .reveal(let i): "Ответ на вопрос \(i + 1)"
        case .leaderboard: "Промежуточные итоги"
        case .review(let i): "Разбор: вопрос \(i + 1) из \(engine.total)"
        case .finished: "Игра окончена"
        }
    }

    private func saveResult() {
        guard !resultSaved, let result = session.makeResult() else { return }
        context.insert(result)
        try? context.save()
        resultSaved = true
    }

    /// Экран не гаснет, пока идёт игра.
    static func setIdleTimer(disabled: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}

#Preview("Пульт ведущего") {
    let session = GameSession(quiz: PreviewData.insertedQuiz(), settings: .default, mode: .family, teamNames: ["Синие", "Красные"])
    NavigationStack {
        HostConsoleView(session: session)
    }
    .modelContainer(PreviewData.emptyContainer)
}
