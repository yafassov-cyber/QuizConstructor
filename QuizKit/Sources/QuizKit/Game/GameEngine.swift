import Foundation

/// Фаза игры.
public enum GamePhase: Sendable, Hashable {
    /// Перед стартом.
    case lobby
    /// Идёт вопрос (индекс с 0).
    case question(Int)
    /// Показан правильный ответ.
    case reveal(Int)
    /// Промежуточная таблица после вопроса.
    case leaderboard(afterQuestion: Int)
    /// Режим «ответы в конце»: разбор ответов по очереди.
    case review(Int)
    /// Игра окончена.
    case finished
}

/// Состояние игры и правила переходов. Чистая логика: время передаётся снаружи.
public struct GameEngine: Sendable {
    public static let maxNameLength = 24

    public let title: String
    public let questions: [GameQuestion]
    public let settings: GameSettings
    public let mode: GameMode
    public private(set) var phase: GamePhase = .lobby
    /// Команды (в «Сотрудниках» — по одной на игрока). Пусто — очки не считаются.
    public private(set) var teams: [TeamScore]
    public private(set) var players: [Player] = []
    /// Ответы: индекс вопроса → команда → ответ.
    public private(set) var answers: [Int: [UUID: AnswerRecord]] = [:]
    /// Счётчик команд «включить медиа»: экран зала играет фрагмент, когда значение меняется.
    public private(set) var mediaCommand = 0

    private var scoredQuestions: Set<Int> = []
    private var questionStartedAt: Date?
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0

    public init(title: String, questions: [GameQuestion], settings: GameSettings = .default,
                mode: GameMode = .family, teamNames: [String] = []) {
        self.title = title
        self.questions = questions
        self.settings = settings
        self.mode = mode
        self.teams = mode == .family
            ? teamNames.compactMap(Self.cleanName).map { TeamScore(name: $0) }
            : []
    }

    public var total: Int { questions.count }
    public var scoringEnabled: Bool { !teams.isEmpty }
    public var isPaused: Bool { pausedAt != nil }

    /// Индекс вопроса, который сейчас на экране.
    public var currentIndex: Int? {
        switch phase {
        case .question(let i), .reveal(let i), .review(let i): i
        case .lobby, .leaderboard, .finished: nil
        }
    }

    public var currentQuestion: GameQuestion? { currentIndex.map { questions[$0] } }

    // MARK: - Таймер

    /// Сколько секунд осталось. `nil` — таймер выключен или сейчас не вопрос.
    public func remaining(at now: Date) -> TimeInterval? {
        guard let duration = settings.timer.duration, let elapsed = elapsed(at: now) else { return nil }
        return max(0, Double(duration) - elapsed)
    }

    /// Сколько секунд идёт вопрос (без пауз). `nil` — сейчас не вопрос.
    public func elapsed(at now: Date) -> TimeInterval? {
        guard case .question = phase, let startedAt = questionStartedAt else { return nil }
        let pausedNow = pausedAt.map { now.timeIntervalSince($0) } ?? 0
        return max(0, now.timeIntervalSince(startedAt) - pausedTotal - pausedNow)
    }

    public func isTimeUp(at now: Date) -> Bool {
        remaining(at: now) == 0
    }

    /// Момент окончания приёма ответов. `nil` — без таймера или на паузе.
    public func deadline() -> Date? {
        guard case .question = phase, pausedAt == nil, let duration = settings.timer.duration,
              let startedAt = questionStartedAt else { return nil }
        return startedAt.addingTimeInterval(Double(duration) + pausedTotal)
    }

    // MARK: - Игроки

    /// Вход игрока (или переподключение по сохранённому `playerID`).
    public mutating func join(name: String, team teamName: String?, playerID: UUID?) -> Result<Player, JoinError> {
        guard mode.acceptsPlayers else { return .failure(.notAccepting) }
        if let playerID, let index = players.firstIndex(where: { $0.id == playerID }) {
            players[index].isConnected = true
            return .success(players[index])
        }
        guard let name = Self.cleanName(name) else { return .failure(.emptyName) }

        switch mode {
        case .family:
            return .failure(.notAccepting)
        case .individual:
            if let index = players.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
                // TODO(решение): игрок без сохранённого id (другой браузер, очищен кэш) возвращается по имени,
                // если прежнее подключение уже отвалилось. Занятое живым игроком имя — ошибка.
                guard !players[index].isConnected else { return .failure(.nameTaken) }
                players[index].isConnected = true
                return .success(players[index])
            }
            let id = playerID ?? UUID()
            teams.append(TeamScore(id: id, name: name))
            let player = Player(id: id, name: name, teamID: id)
            players.append(player)
            return .success(player)
        case .teams:
            guard let teamName = Self.cleanName(teamName ?? "") else { return .failure(.emptyTeam) }
            if let team = teams.first(where: { $0.name.lowercased() == teamName.lowercased() }) {
                if let index = players.firstIndex(where: { $0.teamID == team.id }) {
                    // TODO(решение): капитана можно сменить, только если прежний отключился (сел телефон).
                    guard !players[index].isConnected else { return .failure(.teamHasCaptain(team.name)) }
                    players[index].name = name
                    players[index].isConnected = true
                    return .success(players[index])
                }
                let player = Player(id: playerID ?? UUID(), name: name, teamID: team.id)
                players.append(player)
                return .success(player)
            }
            let team = TeamScore(name: teamName)
            teams.append(team)
            let player = Player(id: playerID ?? UUID(), name: name, teamID: team.id)
            players.append(player)
            return .success(player)
        }
    }

    public mutating func setConnected(_ playerID: UUID, _ connected: Bool) {
        guard let index = players.firstIndex(where: { $0.id == playerID }) else { return }
        players[index].isConnected = connected
    }

    public func player(_ id: UUID) -> Player? { players.first { $0.id == id } }
    public func team(_ id: UUID) -> TeamScore? { teams.first { $0.id == id } }

    /// Команды, ответившие на вопрос (без раскрытия ответов).
    public func answeredTeams(for index: Int) -> Set<UUID> {
        Set(answers[index].map { Array($0.keys) } ?? [])
    }

    /// Ответ команды игрока на вопрос.
    public func answer(of playerID: UUID, for index: Int) -> AnswerRecord? {
        guard let player = player(playerID) else { return nil }
        return answers[index]?[player.teamID]
    }

    /// Ответ с телефона. Каждая команда отвечает один раз; после дедлайна не принимается.
    public mutating func submitAnswer(player playerID: UUID, index: Int, choice: Int?, text: String?,
                                      at now: Date) -> Result<AnswerRecord, AnswerError> {
        guard let player = player(playerID) else { return .failure(.unknownPlayer) }
        guard case .question(let current) = phase, current == index else { return .failure(.notCurrentQuestion) }
        guard !isTimeUp(at: now) else { return .failure(.timeIsUp) }
        guard answers[index]?[player.teamID] == nil else { return .failure(.alreadyAnswered) }

        let draft = questions[index].draft
        let isCorrect: Bool
        var storedChoice: Int?
        var storedText: String?
        if draft.type.isChoice {
            guard let choice, (0...3).contains(choice) else { return .failure(.invalidAnswer) }
            isCorrect = choice == draft.correctIndex
            storedChoice = choice
        } else {
            guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .failure(.invalidAnswer) }
            storedText = String(text.prefix(120))
            isCorrect = AnswerChecker.isCorrect(text, accepted: draft.acceptedAnswers)
        }
        let elapsed = self.elapsed(at: now) ?? 0
        let record = AnswerRecord(playerID: playerID, teamID: player.teamID, choice: storedChoice, text: storedText,
                                  elapsed: elapsed, isCorrect: isCorrect,
                                  points: settings.points(isCorrect: isCorrect, elapsed: elapsed))
        answers[index, default: [:]][player.teamID] = record
        return .success(record)
    }

    // MARK: - Действия ведущего

    /// «Старт».
    public mutating func start(at now: Date) {
        guard phase == .lobby else { return }
        guard !questions.isEmpty else { phase = .finished; return }
        beginQuestion(0, at: now)
    }

    /// Доступна ли кнопка «Показать ответ».
    public var canReveal: Bool {
        if case .question = phase { return settings.revealMode == .afterEachQuestion }
        return false
    }

    /// «Показать ответ».
    public mutating func reveal() {
        guard canReveal, case .question(let i) = phase else { return }
        closeQuestion(i)
        phase = .reveal(i)
    }

    /// «Следующий вопрос» (или «Дальше» — к таблице, разбору, итогам).
    public mutating func advance(at now: Date) {
        switch phase {
        case .lobby:
            start(at: now)
        case .question(let i):
            if settings.revealMode == .afterEachQuestion {
                reveal()
            } else {
                closeQuestion(i)
                afterQuestion(i, at: now)
            }
        case .reveal(let i):
            afterQuestion(i, at: now)
        case .leaderboard(let i):
            beginQuestion(i + 1, at: now)
        case .review(let i):
            phase = i + 1 < total ? .review(i + 1) : .finished
        case .finished:
            break
        }
    }

    /// Подпись основной кнопки ведущего для текущей фазы.
    public var advanceTitle: String {
        switch phase {
        case .lobby: return "Старт"
        case .question:
            return settings.revealMode == .afterEachQuestion ? "Показать ответ" : (isLastQuestion ? "Завершить вопросы" : "Следующий вопрос")
        case .reveal(let i):
            if i + 1 >= total { return settings.revealMode == .atEnd ? "К разбору ответов" : (scoringEnabled ? "К итогам" : "Завершить") }
            return willShowLeaderboard(after: i) ? "Промежуточные итоги" : "Следующий вопрос"
        case .leaderboard: return "Следующий вопрос"
        case .review(let i): return i + 1 < total ? "Следующий ответ" : (scoringEnabled ? "К итогам" : "Завершить")
        case .finished: return "Игра окончена"
        }
    }

    /// «Пауза таймера» / «Продолжить».
    public mutating func togglePause(at now: Date) {
        guard case .question = phase, settings.timer.duration != nil else { return }
        if let pausedAt {
            pausedTotal += now.timeIntervalSince(pausedAt)
            self.pausedAt = nil
        } else {
            pausedAt = now
        }
    }

    /// «+1 / −1» очко команде (ручная корректировка).
    public mutating func adjustScore(team id: TeamScore.ID, by delta: Double) {
        guard let index = teams.firstIndex(where: { $0.id == id }) else { return }
        teams[index].score += delta
    }

    /// «Повторить медиа».
    public mutating func playMedia() {
        guard let question = currentQuestion, question.draft.type.mediaKind != .image, !question.media.isEmpty else { return }
        mediaCommand += 1
    }

    /// «Завершить игру». Ответы на текущий вопрос засчитываются.
    public mutating func finish() {
        if case .question(let i) = phase { closeQuestion(i) }
        phase = .finished
    }

    /// Таблица по убыванию очков (при равенстве — в порядке добавления).
    public var standings: [TeamScore] {
        teams.enumerated()
            .sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }
            .map(\.element)
    }

    // MARK: - Внутреннее

    static func cleanName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxNameLength))
    }

    private var isLastQuestion: Bool { currentIndex.map { $0 + 1 >= total } ?? false }

    private func willShowLeaderboard(after index: Int) -> Bool {
        scoringEnabled && index + 1 < total && settings.showsLeaderboard(afterQuestion: index + 1, of: total)
    }

    private mutating func afterQuestion(_ index: Int, at now: Date) {
        if index + 1 >= total {
            phase = settings.revealMode == .atEnd ? .review(0) : .finished
        } else if willShowLeaderboard(after: index) {
            phase = .leaderboard(afterQuestion: index)
        } else {
            beginQuestion(index + 1, at: now)
        }
    }

    private mutating func beginQuestion(_ index: Int, at now: Date) {
        phase = .question(index)
        questionStartedAt = now
        pausedAt = nil
        pausedTotal = 0
    }

    /// Приём ответов закрыт: таймер останавливается, очки за вопрос начисляются (один раз).
    private mutating func closeQuestion(_ index: Int) {
        questionStartedAt = nil
        pausedAt = nil
        pausedTotal = 0
        guard !scoredQuestions.contains(index) else { return }
        scoredQuestions.insert(index)
        for record in (answers[index] ?? [:]).values {
            if let t = teams.firstIndex(where: { $0.id == record.teamID }) { teams[t].score += record.points }
        }
    }
}
