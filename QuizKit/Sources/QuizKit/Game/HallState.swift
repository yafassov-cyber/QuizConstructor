import Foundation

/// Что показывает экран зала. Одно и то же значение рисуют пульт (превью), внешний дисплей,
/// Apple TV (`QuizHall`) и браузер смарт-ТВ (`/hall`) — поэтому оно Codable.
public enum HallState: Sendable, Hashable {
    case waiting(title: String, subtitle: String)
    case question(QuestionPresentation)
    case leaderboard(LeaderboardPresentation)
}

extension HallState: Codable {
    private enum CodingKeys: String, CodingKey { case kind, title, subtitle, question, leaderboard }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(String.self, forKey: .kind) {
        case "question": self = .question(try c.decode(QuestionPresentation.self, forKey: .question))
        case "leaderboard": self = .leaderboard(try c.decode(LeaderboardPresentation.self, forKey: .leaderboard))
        default: self = .waiting(title: try c.decode(String.self, forKey: .title),
                                 subtitle: try c.decode(String.self, forKey: .subtitle))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .waiting(let title, let subtitle):
            try c.encode("waiting", forKey: .kind)
            try c.encode(title, forKey: .title)
            try c.encode(subtitle, forKey: .subtitle)
        case .question(let question):
            try c.encode("question", forKey: .kind)
            try c.encode(question, forKey: .question)
        case .leaderboard(let leaderboard):
            try c.encode("leaderboard", forKey: .kind)
            try c.encode(leaderboard, forKey: .leaderboard)
        }
    }
}

public struct QuestionPresentation: Sendable, Hashable, Codable {
    public struct Reveal: Sendable, Hashable, Codable {
        public var correctIndex: Int?
        public var acceptedAnswer: String?
        public var fact: String?

        public init(correctIndex: Int?, acceptedAnswer: String?, fact: String?) {
            self.correctIndex = correctIndex
            self.acceptedAnswer = acceptedAnswer
            self.fact = fact
        }
    }

    public var questionID: UUID
    /// С 0.
    public var index: Int
    public var total: Int
    public var type: QuestionType
    public var difficulty: Difficulty
    public var prompt: String
    public var options: [String]
    public var media: [MediaRef]
    /// Секунды до конца; `nil` — без таймера.
    public var remaining: Int?
    public var timerDuration: Int?
    public var isPaused: Bool
    public var reveal: Reveal?
    /// Сколько ответили и сколько всего (в режимах с телефонами); `nil` — не показывать.
    public var answeredCount: Int?
    public var participantCount: Int?

    public init(questionID: UUID, index: Int, total: Int, type: QuestionType, difficulty: Difficulty, prompt: String,
                options: [String], media: [MediaRef], remaining: Int?, timerDuration: Int?, isPaused: Bool,
                reveal: Reveal?, answeredCount: Int? = nil, participantCount: Int? = nil) {
        self.questionID = questionID
        self.index = index
        self.total = total
        self.type = type
        self.difficulty = difficulty
        self.prompt = prompt
        self.options = options
        self.media = media
        self.remaining = remaining
        self.timerDuration = timerDuration
        self.isPaused = isPaused
        self.reveal = reveal
        self.answeredCount = answeredCount
        self.participantCount = participantCount
    }

    public var isTimeUp: Bool { remaining == 0 && reveal == nil }

    /// «ВОПРОС 07 / 30»
    public var counterText: String {
        "Вопрос \(Self.twoDigits(index + 1)) / \(Self.twoDigits(total))"
    }

    /// «0:18»
    public var timerText: String? {
        remaining.map { ClipRange.clock(Double($0)) }
    }

    /// «Ответили 3 из 5»
    public var answeredText: String? {
        guard let answeredCount, let participantCount, participantCount > 0 else { return nil }
        return "Ответили \(answeredCount) из \(participantCount)"
    }

    /// Доля пройденных вопросов для полосы прогресса.
    public var progress: Double {
        total > 0 ? Double(index + 1) / Double(total) : 0
    }

    public func media(inSlot slot: Int) -> MediaRef? { media.first { $0.slot == slot } }

    static func twoDigits(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
}

public struct LeaderboardPresentation: Sendable, Hashable, Codable {
    public var title: String
    public var rows: [TeamScore]
    public var isFinal: Bool

    public init(title: String, rows: [TeamScore], isFinal: Bool) {
        self.title = title
        self.rows = rows
        self.isFinal = isFinal
    }
}

public extension GameEngine {
    func hallState(at now: Date) -> HallState {
        switch phase {
        case .lobby:
            let subtitle = mode.acceptsPlayers && !players.isEmpty
                ? "Подключились: \(players.count)"
                : "Скоро начнём"
            return .waiting(title: title, subtitle: subtitle)
        case .question(let i):
            return .question(presentation(i, at: now, revealed: false))
        case .reveal(let i), .review(let i):
            return .question(presentation(i, at: now, revealed: true))
        case .leaderboard:
            return .leaderboard(LeaderboardPresentation(title: "Промежуточные итоги", rows: standings, isFinal: false))
        case .finished:
            if scoringEnabled {
                return .leaderboard(LeaderboardPresentation(title: "Итоги игры", rows: standings, isFinal: true))
            }
            return .waiting(title: "Игра окончена", subtitle: "Спасибо за игру!")
        }
    }

    private func presentation(_ index: Int, at now: Date, revealed: Bool) -> QuestionPresentation {
        let question = questions[index]
        let draft = question.draft
        let remaining = revealed ? nil : self.remaining(at: now).map { Int($0.rounded(.up)) }
        let counts = mode.acceptsPlayers && !revealed
        return QuestionPresentation(
            questionID: question.id,
            index: index,
            total: total,
            type: draft.type,
            difficulty: draft.difficulty,
            prompt: draft.prompt,
            options: draft.options,
            media: question.media,
            remaining: remaining,
            timerDuration: revealed ? nil : settings.timer.duration,
            isPaused: isPaused,
            reveal: revealed
                ? QuestionPresentation.Reveal(correctIndex: draft.correctIndex,
                                              acceptedAnswer: draft.acceptedAnswers.first,
                                              fact: draft.fact)
                : nil,
            answeredCount: counts ? answeredTeams(for: index).count : nil,
            participantCount: counts ? Set(players.map(\.teamID)).count : nil
        )
    }
}
