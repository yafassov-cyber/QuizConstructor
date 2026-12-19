import Foundation

/// Вопрос как значение (без SwiftData): результат импорта ответа Claude,
/// данные для редактирования и для тестов.
public struct QuestionDraft: Sendable, Hashable, Codable {
    public var type: QuestionType
    public var difficulty: Difficulty
    public var prompt: String
    public var options: [String]
    public var correctIndex: Int?
    public var acceptedAnswers: [String]
    public var fact: String?
    public var sourceURL: String?
    public var mediaHint: String?
    public var mediaLinkHint: String?

    public init(
        type: QuestionType,
        difficulty: Difficulty,
        prompt: String,
        options: [String] = [],
        correctIndex: Int? = nil,
        acceptedAnswers: [String] = [],
        fact: String? = nil,
        sourceURL: String? = nil,
        mediaHint: String? = nil,
        mediaLinkHint: String? = nil
    ) {
        self.type = type
        self.difficulty = difficulty
        self.prompt = prompt
        self.options = options
        self.correctIndex = correctIndex
        self.acceptedAnswers = acceptedAnswers
        self.fact = fact
        self.sourceURL = sourceURL
        self.mediaHint = mediaHint
        self.mediaLinkHint = mediaLinkHint
    }
}
