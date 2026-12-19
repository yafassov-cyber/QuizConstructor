import SwiftUI
import SwiftData
import QuizKit

/// «Как играем?»: выбор режима.
struct PlayView: View {
    let quiz: Quiz
    @State private var setupMode: GameMode?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: quiz.title).qzLabelStyle()
                    Text("Как играем?").font(QZFont.display(32)).foregroundStyle(QZColor.text)
                    Text(verbatim: "\(quiz.approvedQuestions.count) \(Plural.questions(quiz.approvedQuestions.count))")
                        .font(QZFont.body(14)).foregroundStyle(QZColor.textMuted)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) { cards }
                    VStack(spacing: 16) { cards }
                }
            }
            .padding(24)
            .frame(maxWidth: 1100, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Игра")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .qzScreenBackground()
        .navigationDestination(item: $setupMode) { mode in
            GameSetupView(quiz: quiz, mode: mode)
        }
    }

    @ViewBuilder
    private var cards: some View {
        ModeCard(
            title: "Семья у ТВ",
            description: "Вопросы на телевизоре, ответы вслух. Очки отмечает ведущий — или не считайте их вовсе.",
            symbol: "tv",
            accent: QuestionType.fourImages.accent,
            badge: nil
        ) { setupMode = .family }

        ModeCard(
            title: "Сотрудники",
            description: "Каждый отвечает со своего телефона через браузер по QR-коду.",
            symbol: "iphone.gen3",
            accent: QuestionType.imageChoice.accent,
            badge: nil
        ) { setupMode = .individual }

        ModeCard(
            title: "Кафе, много команд",
            description: "Несколько экранов в зале, капитаны команд отвечают с телефонов.",
            symbol: "person.3",
            accent: QuestionType.audioChoice.accent,
            badge: nil
        ) { setupMode = .teams }
    }
}

private struct ModeCard: View {
    let title: LocalizedStringKey
    let description: LocalizedStringKey
    let symbol: String
    let accent: Color
    let badge: LocalizedStringKey?
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Image(systemName: symbol)
                        .font(.system(size: 28))
                        .foregroundStyle(accent)
                        .frame(width: 56, height: 56)
                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: QZRadius.control))
                    Spacer()
                    if let badge {
                        Text(badge).qzLabelStyle()
                    }
                }
                Text(title).font(QZFont.display(22)).foregroundStyle(QZColor.text)
                Text(description)
                    .font(QZFont.body(15))
                    .foregroundStyle(QZColor.textMuted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
            .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.panel))
            .overlay { RoundedRectangle(cornerRadius: QZRadius.panel).strokeBorder(QZColor.line, lineWidth: 1) }
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(RoundedRectangle(cornerRadius: QZRadius.panel))
        }
        .buttonStyle(.plain)
    }
}

/// Настройка игры: правила, а в «Семье у ТВ» — ещё команды и очки.
struct GameSetupView: View {
    let quiz: Quiz
    let mode: GameMode

    @State private var settings = GameSettings.default
    @State private var countScore = true
    @State private var teamNames = ["Команда 1", "Команда 2"]
    @State private var session: GameSession?

    var body: some View {
        Form {
            Section("Правила") {
                Picker("Таймер на вопрос", selection: $settings.timer) {
                    ForEach(GameSettings.Timer.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                Picker("Показ ответа", selection: $settings.revealMode) {
                    ForEach(GameSettings.RevealMode.allCases) { Text(verbatim: $0.title).tag($0) }
                }
            }

            if mode == .family {
                familyScoring
            } else {
                Section {
                    Label(mode == .individual
                          ? "Игроки входят по QR-коду с пульта. Очки начисляются автоматически: верный ответ — 1, за скорость — до +0,5."
                          : "Капитаны входят по QR-коду с пульта и называют команду. Очки начисляются автоматически: верный ответ — 1, за скорость — до +0,5.",
                          systemImage: "qrcode")
                        .font(QZFont.body(14))
                        .foregroundStyle(QZColor.textMuted)
                } header: {
                    Text("Игроки")
                }
            }

            Section {
                Button {
                    let names = mode == .family && countScore ? teamNames : []
                    let session = GameSession(quiz: quiz, settings: settings, mode: mode, teamNames: names)
                    HallDisplayHub.shared.session = session
                    self.session = session
                } label: {
                    Label("К пульту ведущего", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.qzPrimary)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .qzScreenBackground()
        .navigationTitle(Text(verbatim: mode.title))
        .navigationDestination(item: $session) { session in
            HostConsoleView(session: session)
        }
        .onChange(of: session) { previous, current in
            // Ведущий вернулся с пульта — игра закрывается, экран зала возвращается к заставке.
            guard current == nil, let previous else { return }
            previous.close()
            if HallDisplayHub.shared.session === previous { HallDisplayHub.shared.session = nil }
            HostConsoleView.setIdleTimer(disabled: false)
        }
    }

    @ViewBuilder
    private var familyScoring: some View {
        Section {
            Toggle("Считать очки", isOn: $countScore)
            if countScore {
                ForEach(teamNames.indices, id: \.self) { index in
                    HStack {
                        TextField("Название команды", text: name(index))
                        if teamNames.count > 1 {
                            Button {
                                teamNames.remove(at: index)
                            } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(QZColor.error)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Удалить команду"))
                        }
                    }
                }
                if teamNames.count < 12 {
                    Button("Добавить команду", systemImage: "plus") {
                        teamNames.append("Команда \(teamNames.count + 1)")
                    }
                }
            }
        } header: {
            Text("Очки")
        } footer: {
            Text(countScore
                 ? "Ведущий начисляет очки кнопками +1 / −1. Таблица — после каждых 10 вопросов и в конце."
                 : "Играем просто так: без очков и таблиц.")
        }
    }

    private func name(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < teamNames.count ? teamNames[index] : "" },
            set: { if index < teamNames.count { teamNames[index] = $0 } }
        )
    }
}

extension GameSession: Hashable {
    nonisolated static func == (lhs: GameSession, rhs: GameSession) -> Bool { lhs === rhs }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

#Preview("Как играем?") {
    NavigationStack {
        PlayView(quiz: PreviewData.insertedQuiz())
    }
    .modelContainer(PreviewData.emptyContainer)
}

#Preview("Настройка: Кафе") {
    NavigationStack {
        GameSetupView(quiz: PreviewData.insertedQuiz(), mode: .teams)
    }
    .modelContainer(PreviewData.emptyContainer)
}
