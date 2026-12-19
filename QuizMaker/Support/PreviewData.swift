import Foundation
import SwiftData
import QuizKit

/// Тестовые данные для #Preview.
@MainActor
enum PreviewData {
    static let request = QuizRequest(
        topic: "Фильмы",
        subcategory: "Сериалы 2000-х",
        targetCount: 30,
        difficulty: .medium,
        shares: [.fourImages: 20, .imageChoice: 30, .imageInput: 10, .audioChoice: 20, .videoChoice: 20]
    )

    static let questions: [QuestionDraft] = [
        QuestionDraft(type: .imageChoice, difficulty: .medium, prompt: "Из какого сериала этот кадр?",
                      options: ["Доктор Хаус", "Клиника", "Скорая помощь", "Анатомия страсти"], correctIndex: 1,
                      fact: "«Клиника» выходила с 2001 по 2010 год.",
                      mediaHint: "Кадр из сериала «Клиника»: главные герои в коридоре больницы"),
        QuestionDraft(type: .imageInput, difficulty: .medium, prompt: "Назовите фамилию этого врача",
                      acceptedAnswers: ["Хаус", "House"], mediaHint: "Портрет доктора Хауса"),
        QuestionDraft(type: .audioChoice, difficulty: .medium, prompt: "Из какого сериала эта заставка?",
                      options: ["Анатомия страсти", "Доктор Хаус", "Клиника", "Скорая помощь"], correctIndex: 1,
                      mediaHint: "Заставка «Доктора Хауса», 0–20 сек"),
        QuestionDraft(type: .fourImages, difficulty: .medium, prompt: "На каком кадре машина времени из «Доктора Кто»?",
                      options: ["Синяя полицейская будка", "Фургон в пустыне", "Жёлтое такси", "Красная телефонная будка"],
                      correctIndex: 0, mediaHint: "Четыре кадра: ТАРДИС, фургон, такси, телефонная будка"),
        QuestionDraft(type: .videoChoice, difficulty: .medium, prompt: "Из какого сериала этот фрагмент?",
                      options: ["Декстер", "Во все тяжкие", "Побег", "Прослушка"], correctIndex: 1,
                      mediaHint: "Сцена из пилотной серии: фургон в пустыне, 0–15 сек",
                      mediaLinkHint: "https://example.com/where-to-find"),
    ]

    static func makeQuiz(status: QuizStatus = .reviewing) -> Quiz {
        let quiz = Quiz(topic: request.topic, subcategory: request.subcategory, targetCount: request.targetCount,
                        difficulty: request.difficulty, typeShares: request.shares, status: status)
        quiz.questions = questions.enumerated().map { Question(order: $0.offset, draft: $0.element) }
        return quiz
    }

    static let container: ModelContainer = {
        let schema = Schema(QuizSchema.models)
        let container = try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        container.mainContext.insert(makeQuiz(status: .reviewing))
        let ready = makeQuiz(status: .ready)
        ready.title = "История · Древний Рим"
        ready.difficulty = .hard
        container.mainContext.insert(ready)
        let draft = makeQuiz(status: .draft)
        draft.title = "Музыка · Рок 90-х"
        draft.questions = []
        container.mainContext.insert(draft)
        return container
    }()

    /// Квиз, добавленный в пустой контейнер (чтобы правки в превью сохранялись).
    static func insertedQuiz() -> Quiz {
        let quiz = makeQuiz()
        emptyContainer.mainContext.insert(quiz)
        return quiz
    }

    static let emptyContainer: ModelContainer = {
        try! ModelContainer(for: Schema(QuizSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }()
}
