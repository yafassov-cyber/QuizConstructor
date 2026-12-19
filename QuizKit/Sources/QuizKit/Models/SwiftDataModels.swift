#if canImport(SwiftData)
import Foundation
import SwiftData

@Model public final class Quiz {
    public var id: UUID
    public var title: String
    public var topic: String
    public var subcategory: String
    /// 1...50
    public var targetCount: Int
    public var difficulty: Difficulty
    /// QuestionType.rawValue -> процент, сумма = 100
    public var typeShares: [String: Int]
    public var createdAt: Date
    public var status: QuizStatus
    @Relationship(deleteRule: .cascade, inverse: \Question.quiz)
    public var questions: [Question]

    public init(
        id: UUID = UUID(),
        topic: String,
        subcategory: String,
        targetCount: Int,
        difficulty: Difficulty,
        typeShares: [QuestionType: Int],
        createdAt: Date = .now,
        status: QuizStatus = .draft
    ) {
        self.id = id
        self.title = Quiz.makeTitle(topic: topic, subcategory: subcategory)
        self.topic = topic
        self.subcategory = subcategory
        self.targetCount = targetCount
        self.difficulty = difficulty
        self.typeShares = Dictionary(uniqueKeysWithValues: typeShares.map { ($0.key.rawValue, $0.value) })
        self.createdAt = createdAt
        self.status = status
        self.questions = []
    }

    /// «Фильмы · Сериалы 2000-х»
    public static func makeTitle(topic: String, subcategory: String) -> String {
        "\(topic) · \(subcategory)"
    }

    public var shares: [QuestionType: Int] {
        var result: [QuestionType: Int] = [:]
        for type in QuestionType.allCases { result[type] = typeShares[type.rawValue] ?? 0 }
        return result
    }

    public var sortedQuestions: [Question] { questions.sorted { $0.order < $1.order } }
    public var approvedQuestions: [Question] { sortedQuestions.filter(\.isApproved) }

    /// Параметры, с которыми квиз был заказан.
    public var request: QuizRequest {
        QuizRequest(topic: topic, subcategory: subcategory, targetCount: targetCount, difficulty: difficulty, shares: shares)
    }

    /// Копия квиза со всеми вопросами и медиа.
    public func duplicate() -> Quiz {
        let copy = Quiz(topic: topic, subcategory: subcategory, targetCount: targetCount,
                        difficulty: difficulty, typeShares: shares, status: status)
        copy.title = "\(title) (копия)"
        copy.questions = sortedQuestions.map { $0.duplicate() }
        return copy
    }
}

@Model public final class Question {
    public var id: UUID
    public var order: Int
    public var type: QuestionType
    public var difficulty: Difficulty
    public var prompt: String
    /// 4 варианта (для fourImages — подписи кадров)
    public var options: [String]
    /// для типов с выбором
    public var correctIndex: Int?
    /// для imageInput: правильный ответ и варианты написания
    public var acceptedAnswers: [String]
    public var fact: String?
    public var sourceURL: String?
    /// что приложить: «заставка сериала …»
    public var mediaHint: String?
    /// ссылка-подсказка от Claude (только как справка)
    public var mediaLinkHint: String?
    public var isApproved: Bool
    @Relationship(deleteRule: .cascade, inverse: \MediaAsset.question)
    public var media: [MediaAsset]
    public var quiz: Quiz?

    public init(order: Int, draft: QuestionDraft, isApproved: Bool = false) {
        self.id = UUID()
        self.order = order
        self.type = draft.type
        self.difficulty = draft.difficulty
        self.prompt = draft.prompt
        self.options = draft.options
        self.correctIndex = draft.correctIndex
        self.acceptedAnswers = draft.acceptedAnswers
        self.fact = draft.fact
        self.sourceURL = draft.sourceURL
        self.mediaHint = draft.mediaHint
        self.mediaLinkHint = draft.mediaLinkHint
        self.isApproved = isApproved
        self.media = []
    }

    public var draft: QuestionDraft {
        get {
            QuestionDraft(type: type, difficulty: difficulty, prompt: prompt, options: options,
                          correctIndex: correctIndex, acceptedAnswers: acceptedAnswers, fact: fact,
                          sourceURL: sourceURL, mediaHint: mediaHint, mediaLinkHint: mediaLinkHint)
        }
        set {
            type = newValue.type
            difficulty = newValue.difficulty
            prompt = newValue.prompt
            options = newValue.options
            correctIndex = newValue.correctIndex
            acceptedAnswers = newValue.acceptedAnswers
            fact = newValue.fact
            sourceURL = newValue.sourceURL
            mediaHint = newValue.mediaHint
            mediaLinkHint = newValue.mediaLinkHint
        }
    }

    /// Все ли медиаслоты заполнены.
    public var hasAllMedia: Bool {
        Set(media.map(\.slot)).count >= type.mediaSlots
    }

    func duplicate() -> Question {
        let copy = Question(order: order, draft: draft, isApproved: isApproved)
        copy.media = media.map { $0.duplicate() }
        return copy
    }
}

@Model public final class MediaAsset {
    public var id: UUID
    public var kind: MediaKind
    /// для fourImages: 0...3, иначе 0
    public var slot: Int
    @Attribute(.externalStorage) public var data: Data
    /// тип файла (UTI)
    public var uti: String
    /// начало фрагмента, сек
    public var clipStart: Double?
    /// конец фрагмента, сек
    public var clipEnd: Double?
    public var question: Question?

    public init(kind: MediaKind, slot: Int = 0, data: Data, uti: String, clipStart: Double? = nil, clipEnd: Double? = nil) {
        self.id = UUID()
        self.kind = kind
        self.slot = slot
        self.data = data
        self.uti = uti
        self.clipStart = clipStart
        self.clipEnd = clipEnd
    }

    func duplicate() -> MediaAsset {
        MediaAsset(kind: kind, slot: slot, data: data, uti: uti, clipStart: clipStart, clipEnd: clipEnd)
    }
}

/// Итоговая таблица результатов игры (единственное, что сохраняется после игры).
@Model public final class GameResult {
    public var id: UUID
    public var quizTitle: String
    public var playedAt: Date
    /// Строки таблицы: имя игрока или команды и очки.
    public var rows: [GameResultRow]

    public init(quizTitle: String, playedAt: Date = .now, rows: [GameResultRow]) {
        self.id = UUID()
        self.quizTitle = quizTitle
        self.playedAt = playedAt
        self.rows = rows
    }
}

public struct GameResultRow: Codable, Hashable, Sendable {
    public var name: String
    public var score: Double

    public init(name: String, score: Double) {
        self.name = name
        self.score = score
    }
}

public enum QuizSchema {
    public static let models: [any PersistentModel.Type] = [Quiz.self, Question.self, MediaAsset.self, GameResult.self]
}
#endif
