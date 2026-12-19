import Foundation

/// Проверенные параметры квиза, по которым собирается запрос.
public struct QuizRequest: Sendable, Hashable, Codable {
    public static let countRange = 1...50
    public static let maxReserve = 75

    public var topic: String
    public var subcategory: String
    /// Сколько вопросов будет в квизе (M).
    public var targetCount: Int
    public var difficulty: Difficulty
    public var shares: [QuestionType: Int]

    public init(topic: String, subcategory: String, targetCount: Int, difficulty: Difficulty, shares: [QuestionType: Int]) {
        self.topic = topic
        self.subcategory = subcategory
        self.targetCount = targetCount
        self.difficulty = difficulty
        self.shares = shares
    }

    /// Сколько вопросов попросить у Claude (с запасом).
    public var reserve: Int { reserveCount(for: targetCount) }
    /// Сколько просить по каждому типу.
    public var reserveByType: [QuestionType: Int] { distribute(total: reserve, shares: shares) }
    /// Сколько утвердить по каждому типу (подсказка на экране утверждения).
    public var targetByType: [QuestionType: Int] { distribute(total: targetCount, shares: shares) }
}
