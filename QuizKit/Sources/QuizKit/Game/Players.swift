import Foundation

/// Режим игры (раздел 9.1).
public enum GameMode: String, Codable, Sendable, CaseIterable {
    /// «Семья у ТВ»: ответы вслух, очки — вручную.
    case family
    /// «Сотрудники»: каждый за себя со своего телефона.
    case individual
    /// «Кафе, много команд»: капитан отвечает за команду.
    case teams

    public var title: String {
        switch self {
        case .family: "Семья у ТВ"
        case .individual: "Сотрудники"
        case .teams: "Кафе, много команд"
        }
    }

    public var acceptsPlayers: Bool { self != .family }
}

/// Участник с телефона. В режиме «Сотрудники» у каждого своя «команда» из одного человека.
public struct Player: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    /// Команда, за которую идут очки.
    public var teamID: UUID
    public var isConnected: Bool

    public init(id: UUID = UUID(), name: String, teamID: UUID, isConnected: Bool = true) {
        self.id = id
        self.name = name
        self.teamID = teamID
        self.isConnected = isConnected
    }
}

/// Ответ игрока (или капитана) на вопрос.
public struct AnswerRecord: Sendable, Hashable {
    public var playerID: UUID
    public var teamID: UUID
    public var choice: Int?
    public var text: String?
    /// Секунд с показа вопроса (без пауз).
    public var elapsed: Double
    public var isCorrect: Bool
    public var points: Double
}

public enum JoinError: Error, Equatable, Sendable {
    case notAccepting
    case emptyName
    case nameTaken
    case emptyTeam
    case teamHasCaptain(String)

    public var message: String {
        switch self {
        case .notAccepting: "В этой игре ответы с телефонов не принимаются."
        case .emptyName: "Введите имя (до 24 символов)."
        case .nameTaken: "Это имя уже занято — добавьте фамилию или цифру."
        case .emptyTeam: "Введите название команды (до 24 символов)."
        case .teamHasCaptain(let team): "У команды «\(team)» уже есть капитан."
        }
    }
}

public enum AnswerError: Error, Equatable, Sendable {
    case unknownPlayer
    case notCurrentQuestion
    case timeIsUp
    case alreadyAnswered
    case invalidAnswer

    public var message: String {
        switch self {
        case .unknownPlayer: "Игрок не найден — войдите заново."
        case .notCurrentQuestion: "Этот вопрос уже закрыт."
        case .timeIsUp: "Время вышло — ответ не принят."
        case .alreadyAnswered: "Ответ уже принят."
        case .invalidAnswer: "Выберите вариант или введите ответ."
        }
    }
}
