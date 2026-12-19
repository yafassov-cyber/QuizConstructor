import Foundation

/// Источник вопросов. В MVP — обмен с Claude через буфер обмена.
/// Позже сюда можно добавить, например, генерацию на Foundation Models, если Apple добавит русский язык.
public protocol QuestionGenerator: Sendable {
    /// Набор вопросов с запасом по параметрам квиза.
    func generate(_ request: QuizRequest) async throws -> ImportReport
    /// Один вопрос взамен указанного.
    func generateReplacement(for question: QuestionDraft, request: QuizRequest, existingPrompts: [String]) async throws -> QuestionDraft
}

/// Мост к пользователю: показать запрос и дождаться ответа, который автор вставит из Claude.
/// Реализуется экраном обмена.
public protocol ClipboardExchange: Sendable {
    /// Показывает запрос автору и ждёт текст ответа. Отмена — `CancellationError`.
    func exchange(prompt: String, expectedCount: Int) async throws -> String
}

public enum GeneratorError: Error, Equatable, Sendable {
    case replacementTypeMismatch(expected: QuestionType, found: QuestionType)

    public var message: String {
        switch self {
        case .replacementTypeMismatch(let expected, let found):
            "Нужен вопрос типа «\(expected.title)», а пришёл «\(found.title)». Попросите Claude ещё раз."
        }
    }
}

/// Генерация через приложение Claude: запрос копируется в буфер, ответ вставляется обратно.
public struct ClipboardClaudeGenerator: QuestionGenerator {
    public let bridge: any ClipboardExchange

    public init(bridge: any ClipboardExchange) {
        self.bridge = bridge
    }

    public func generate(_ request: QuizRequest) async throws -> ImportReport {
        let response = try await bridge.exchange(prompt: PromptBuilder.build(request), expectedCount: request.reserve)
        return try ResponseParser.parse(response, expected: request.reserveByType, fallbackDifficulty: request.difficulty)
    }

    public func generateReplacement(for question: QuestionDraft, request: QuizRequest, existingPrompts: [String]) async throws -> QuestionDraft {
        let prompt = PromptBuilder.buildReplacement(for: question, request: request, existingPrompts: existingPrompts)
        let response = try await bridge.exchange(prompt: prompt, expectedCount: 1)
        let report = try ResponseParser.parse(response, fallbackDifficulty: question.difficulty)
        return try Self.pickReplacement(from: report, type: question.type)
    }

    /// Берёт из ответа вопрос нужного типа.
    public static func pickReplacement(from report: ImportReport, type: QuestionType) throws(GeneratorError) -> QuestionDraft {
        if let match = report.questions.first(where: { $0.type == type }) { return match }
        throw .replacementTypeMismatch(expected: type, found: report.questions[0].type)
    }
}
