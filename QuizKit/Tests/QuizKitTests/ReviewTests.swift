import Testing
@testable import QuizKit

@Suite("Утверждение вопросов")
struct ReviewSummaryTests {
    private func items(_ spec: [(QuestionType, Bool, Bool)]) -> [ReviewItem] {
        spec.enumerated().map { ReviewItem(type: $0.element.0, prompt: "Вопрос \($0.offset + 1)",
                                           isApproved: $0.element.1, hasAllMedia: $0.element.2) }
    }

    @Test("Счётчик и подсказки по типам")
    func counters() {
        let list = items([(.imageChoice, true, true), (.imageChoice, true, false), (.imageChoice, false, true),
                          (.audioChoice, true, true)])
        let summary = ReviewSummary(items: list, target: 4, targetByType: [.imageChoice: 3, .audioChoice: 1])
        #expect(summary.counterText == "Выбрано 3 из 4")
        #expect(summary.typeHint(for: .imageChoice) == "Картинка + 4 ответа: выбрано 2 из 3")
        #expect(summary.typeHint(for: .audioChoice) == "Аудио + 4 ответа: выбрано 1 из 1")
        #expect(summary.relevantTypes == [.imageChoice, .audioChoice])
        #expect(summary.byType[.imageChoice]?.available == 3)
    }

    @Test("Меньше M — «Выберите ещё N», сохранить нельзя")
    func needMore() {
        let summary = ReviewSummary(items: items([(.imageChoice, true, true)]), target: 4, targetByType: [:])
        #expect(summary.saveDecision == .adjustSelection("Выберите ещё 3"))
    }

    @Test("Больше M — «Снимите отметку с N», сохранить нельзя")
    func tooMany() {
        let list = items(Array(repeating: (.imageChoice, true, true), count: 5))
        let summary = ReviewSummary(items: list, target: 3, targetByType: [:])
        #expect(summary.saveDecision == .adjustSelection("Снимите отметку с 2"))
    }

    @Test("Ровно M, но без медиа — предупреждение со списком выбранных без файлов")
    func missingMedia() {
        let list = items([(.imageChoice, true, false), (.audioChoice, true, true), (.videoChoice, false, false)])
        let summary = ReviewSummary(items: list, target: 2, targetByType: [:])
        guard case .confirmMissingMedia(let missing) = summary.saveDecision else {
            Issue.record("Ожидалось предупреждение о медиа"); return
        }
        // Невыбранный вопрос без медиа в список не попадает.
        #expect(missing.map(\.prompt) == ["Вопрос 1"])
    }

    @Test("Ровно M и все медиа на месте — можно сохранять")
    func save() {
        let list = items([(.imageChoice, true, true), (.audioChoice, true, true), (.videoChoice, false, false)])
        #expect(ReviewSummary(items: list, target: 2, targetByType: [:]).saveDecision == .save)
    }

    @Test("Фильтр по типу и «Только с недостающими медиа»")
    func filter() {
        let list = items([(.imageChoice, true, true), (.imageChoice, false, false), (.audioChoice, true, false)])
        #expect(ReviewSummary.filter(list, type: nil, onlyMissingMedia: false).count == 3)
        #expect(ReviewSummary.filter(list, type: .imageChoice, onlyMissingMedia: false).count == 2)
        #expect(ReviewSummary.filter(list, type: nil, onlyMissingMedia: true).map(\.prompt) == ["Вопрос 2", "Вопрос 3"])
        #expect(ReviewSummary.filter(list, type: .imageChoice, onlyMissingMedia: true).map(\.prompt) == ["Вопрос 2"])
        #expect(ReviewSummary.counts(list)[.imageChoice] == 2)
        #expect(ReviewSummary.counts(list)[.videoChoice] == 0)
    }
}

@Suite("Редактирование вопроса")
struct QuestionValidatorTests {
    private let choice = QuestionDraft(type: .imageChoice, difficulty: .medium, prompt: " Вопрос ",
                                       options: ["А", "Б", "В", "Г"], correctIndex: 2)

    @Test("Корректный вопрос с выбором")
    func valid() {
        #expect(QuestionValidator.problems(choice).isEmpty)
    }

    @Test("Пустой текст, пустой вариант, повторы, нет правильного")
    func choiceProblems() {
        var draft = choice
        draft.prompt = "  "
        draft.options = ["А", " ", "В", "Г"]
        draft.correctIndex = nil
        #expect(QuestionValidator.problems(draft) == ["Введите текст вопроса", "Заполните все 4 варианта", "Отметьте правильный вариант"])
        draft = choice
        draft.options = ["А", "б", "Б", "Г"]
        #expect(QuestionValidator.problems(draft) == ["Варианты не должны повторяться"])
        draft = choice
        draft.options = ["А", "Б"]
        #expect(QuestionValidator.problems(draft) == ["Заполните все 4 варианта"])
    }

    @Test("Ввод ответа: нужен хотя бы один допустимый ответ")
    func input() {
        var draft = QuestionDraft(type: .imageInput, difficulty: .easy, prompt: "Город?", acceptedAnswers: [" ", ""])
        #expect(QuestionValidator.problems(draft) == ["Добавьте хотя бы один правильный ответ"])
        draft.acceptedAnswers = ["Москва", "москва ", "Moscow"]
        #expect(QuestionValidator.problems(draft).isEmpty)
        #expect(draft.normalized().acceptedAnswers == ["Москва", "Moscow"])
    }

    @Test("Ссылки только https://")
    func links() {
        var draft = choice
        draft.sourceURL = "http://example.com"
        draft.mediaLinkHint = "https://example.com/video"
        #expect(QuestionValidator.problems(draft) == ["Ссылка на источник должна начинаться с https://"])
        draft.sourceURL = "  "
        #expect(QuestionValidator.problems(draft).isEmpty)
    }

    @Test("Смена типа на ввод очищает варианты, на выбор — допустимые ответы")
    func normalizeOnTypeChange() {
        var draft = choice
        draft.type = .imageInput
        draft.acceptedAnswers = ["Ответ"]
        let input = draft.normalized()
        #expect(input.options.isEmpty)
        #expect(input.correctIndex == nil)
        #expect(input.prompt == "Вопрос")

        var back = input
        back.type = .audioChoice
        let choiceAgain = back.normalized()
        #expect(choiceAgain.options == ["", "", "", ""])
        #expect(choiceAgain.acceptedAnswers.isEmpty)
    }
}

@Suite("Фрагмент аудио и видео")
struct ClipRangeTests {
    @Test("По умолчанию: аудио 0–30, видео 0–15, не длиннее файла")
    func defaults() {
        #expect(ClipRange.defaultRange(for: .audio, duration: 200) == ClipRange(start: 0, end: 30))
        #expect(ClipRange.defaultRange(for: .video, duration: 200) == ClipRange(start: 0, end: 15))
        #expect(ClipRange.defaultRange(for: .audio, duration: 12.5) == ClipRange(start: 0, end: 12.5))
        #expect(ClipRange.defaultRange(for: .image, duration: 10) == nil)
    }

    @Test("Приведение к границам файла и минимальной длине")
    func clamp() {
        #expect(ClipRange(start: -5, end: 300).clamped(toDuration: 100) == ClipRange(start: 0, end: 100))
        #expect(ClipRange(start: 40, end: 40).clamped(toDuration: 100) == ClipRange(start: 40, end: 41))
        #expect(ClipRange(start: 50, end: 20).clamped(toDuration: 100) == ClipRange(start: 50, end: 51))
        #expect(ClipRange(start: 100, end: 100).clamped(toDuration: 100) == ClipRange(start: 99, end: 100))
        #expect(ClipRange(start: 0, end: 0.3).clamped(toDuration: 0.5) == ClipRange(start: 0, end: 0.5))
    }

    @Test("Подписи времени")
    func labels() {
        #expect(ClipRange.clock(18) == "0:18")
        #expect(ClipRange.clock(65.9) == "1:05")
        #expect(ClipRange(start: 5, end: 20).label == "0:05 – 0:20 · 15 сек")
    }
}
