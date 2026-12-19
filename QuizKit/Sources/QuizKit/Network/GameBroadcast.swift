import Foundation

/// Что отправить каждому клиенту в текущем состоянии игры. Чистые функции — их легко тестировать.
public enum GameBroadcast {
    public static func welcome(engine: GameEngine, player: Player?, role: ClientMessage.Role, baseURL: String? = nil) -> ServerMessage {
        .welcome(ServerMessage.Welcome(
            role: role,
            playerId: player?.id,
            name: player?.name,
            team: engine.mode == .teams ? player.flatMap { engine.team($0.teamID)?.name } : nil,
            mode: engine.mode,
            title: engine.title,
            baseURL: baseURL
        ))
    }

    /// Экран игрока. `playerID == nil` — ещё не вошёл (видит лобби с формой входа).
    public static func playerMessage(engine: GameEngine, playerID: UUID?, now: Date) -> ServerMessage {
        switch engine.phase {
        case .lobby:
            return lobby(engine)
        case .question(let index):
            let record = playerID.flatMap { engine.answer(of: $0, for: index) }
            if engine.isTimeUp(at: now) {
                return .locked(index: index, answered: record != nil)
            }
            let draft = engine.questions[index].draft
            return .question(ServerMessage.PlayerQuestion(
                index: index,
                total: engine.total,
                type: draft.type.wireName,
                difficulty: draft.difficulty,
                prompt: draft.prompt,
                options: draft.options,
                deadline: engine.deadline()?.timeIntervalSince1970,
                remaining: engine.remaining(at: now).map { Int($0.rounded(.up)) },
                paused: engine.isPaused,
                answered: record != nil,
                choice: record?.choice,
                text: record?.text,
                canAnswer: playerID.flatMap { engine.player($0) } != nil
            ))
        case .reveal(let index), .review(let index):
            let draft = engine.questions[index].draft
            let record = playerID.flatMap { engine.answer(of: $0, for: index) }
            // В режиме «ответы в конце» очки за вопрос уже начислены, но разбор идёт после всех вопросов.
            let you = playerID.flatMap { engine.player($0) }.map { _ in
                ServerMessage.YourResult(answered: record != nil, correct: record?.isCorrect ?? false, points: record?.points ?? 0)
            }
            return .reveal(ServerMessage.PlayerReveal(
                index: index,
                total: engine.total,
                prompt: draft.prompt,
                options: draft.options,
                correctIndex: draft.correctIndex,
                acceptedAnswer: draft.acceptedAnswers.first,
                fact: draft.fact,
                scores: scores(engine, playerID: playerID),
                you: you
            ))
        case .leaderboard:
            return .results(ServerMessage.Results(title: "Промежуточные итоги", scores: scores(engine, playerID: playerID), final: false))
        case .finished:
            return .results(ServerMessage.Results(title: "Итоги игры", scores: scores(engine, playerID: playerID), final: true))
        }
    }

    public static func hallMessage(engine: GameEngine, now: Date) -> ServerMessage {
        .hall(state: engine.hallState(at: now), mediaCommand: engine.mediaCommand)
    }

    /// Все медиа выбранных вопросов (для предзагрузки на экранах зала).
    /// `extensions` — расширение файла по id («heic», «mp4»).
    public static func preload(engine: GameEngine, extensions: [UUID: String] = [:]) -> ServerMessage {
        .preload(assets: engine.questions.flatMap(\.media).map {
            ServerMessage.PreloadItem(id: $0.id, kind: $0.kind, path: mediaPath(id: $0.id, ext: extensions[$0.id]))
        })
    }

    /// `/media/<id>.<ext>`
    public static func mediaPath(id: UUID, ext: String?) -> String {
        "/media/\(id.uuidString)" + (ext.map { ".\($0)" } ?? "")
    }

    static func lobby(_ engine: GameEngine) -> ServerMessage {
        .lobby(ServerMessage.Lobby(
            title: engine.title,
            mode: engine.mode,
            players: engine.players.map {
                ServerMessage.LobbyPlayer(id: $0.id, name: $0.name,
                                          team: engine.mode == .teams ? engine.team($0.teamID)?.name : nil,
                                          connected: $0.isConnected)
            },
            teams: engine.mode == .teams ? engine.teams.map(\.name) : []
        ))
    }

    static func scores(_ engine: GameEngine, playerID: UUID?) -> [ServerMessage.Score] {
        let teamID = playerID.flatMap { engine.player($0)?.teamID }
        return engine.standings.map { ServerMessage.Score(name: $0.name, score: $0.score, isYou: $0.id == teamID) }
    }
}
