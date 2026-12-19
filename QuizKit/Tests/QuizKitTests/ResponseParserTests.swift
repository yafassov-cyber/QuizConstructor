import Foundation
import Testing
@testable import QuizKit

@Suite("Парсер и валидатор ответа Claude")
struct ResponseParserTests {
    /// Пример ответа из раздела 6.3 ТЗ.
    static let example = """
    {
      "version": 1,
      "topic": "Фильмы",
      "subcategory": "Сериалы 2000-х",
      "difficulty": "medium",
      "questions": [
        {
          "type": "image_choice",
          "prompt": "Из какого сериала этот кадр?",
          "options": ["Доктор Хаус", "Клиника", "Скорая помощь", "Анатомия страсти"],
          "correct_index": 1,
          "accepted_answers": [],
          "fact": "«Клиника» выходила с 2001 по 2010 год.",
          "source_url": "https://ru.wikipedia.org/wiki/Клиника_(телесериал)",
          "media_hint": "Кадр из сериала «Клиника»: главные герои в коридоре больницы",
          "media_link": null
        }
      ]
    }
    """

    @Test("Пример из ТЗ импортируется")
    func example() throws {
        let report = try ResponseParser.parse(Self.example)
        #expect(report.questions.count == 1)
        #expect(report.skipped.isEmpty)
        let question = try #require(report.questions.first)
        #expect(question.type == .imageChoice)
        #expect(question.correctIndex == 1)
        #expect(question.options[1] == "Клиника")
        #expect(question.difficulty == .medium)
        #expect(question.sourceURL == "https://ru.wikipedia.org/wiki/Клиника_(телесериал)")
        #expect(question.mediaLinkHint == nil)
    }

    @Test("Пример в обёртке ```json с текстом вокруг импортируется")
    func fenced() throws {
        let wrapped = "Вот вопросы:\n\n```json\n\(Self.example)\n```\n\nУдачной игры!"
        #expect(try ResponseParser.parse(wrapped).questions.count == 1)
        let plainFence = "```\n\(Self.example)\n```"
        #expect(try ResponseParser.parse(plainFence).questions.count == 1)
    }

    @Test("JSON с текстом вокруг без блока кода тоже находится")
    func surroundingText() throws {
        let text = "Конечно! \(Self.example) Если нужно, добавлю ещё."
        #expect(try ResponseParser.parse(text).questions.count == 1)
    }

    @Test("Фигурные скобки внутри строк не сбивают поиск конца JSON")
    func bracesInStrings() throws {
        let json = #"{"questions":[{"type":"image_input","prompt":"Что значит {x}?","accepted_answers":["икс }"]}]} хвост }"#
        let report = try ResponseParser.parse(json)
        #expect(report.questions.first?.acceptedAnswers == ["икс }"])
    }

    @Test("Фикстура: 45 вопросов, все пять типов по 9")
    func fixture() throws {
        let url = try #require(Bundle.module.url(forResource: "sample_response", withExtension: "json", subdirectory: "Fixtures"))
        let text = try String(contentsOf: url, encoding: .utf8)
        let expected = distribute(total: 45, shares: RequestForm.equalShares)
        let report = try ResponseParser.parse(text, expected: expected)
        #expect(report.questions.count == 45)
        #expect(report.skipped.isEmpty)
        #expect(report.warnings.isEmpty)
        #expect(report.countsByType.values.allSatisfy { $0 == 9 })
        #expect(report.summary == "Импортировано 45")
    }

    @Test("Битые вопросы пропускаются с понятными причинами")
    func brokenQuestionsSkipped() throws {
        let json = """
        {"difficulty": "hard", "questions": [
          {"type": "image_choice", "prompt": "Хороший", "options": ["А","Б","В","Г"], "correct_index": 2},
          {"type": "true_false", "prompt": "Неизвестный тип"},
          {"type": "image_choice", "prompt": "   ", "options": ["А","Б","В","Г"], "correct_index": 0},
          {"type": "audio_choice", "prompt": "Три варианта", "options": ["А","Б","В"], "correct_index": 0},
          {"type": "video_choice", "prompt": "Повторы", "options": ["А","Б","а","Г"], "correct_index": 0},
          {"type": "four_images", "prompt": "Пустой вариант", "options": ["А","","В","Г"], "correct_index": 0},
          {"type": "image_choice", "prompt": "Индекс вне диапазона", "options": ["А","Б","В","Г"], "correct_index": 4},
          {"type": "image_input", "prompt": "Нет ответов", "accepted_answers": ["  "]},
          {"type": "image_choice", "prompt": 42},
          "просто строка",
          {"type": "image_input", "prompt": "Хороший ввод", "accepted_answers": ["Нью-Йорк", "нью-йорк", "NY"]}
        ]}
        """
        let report = try ResponseParser.parse(json)
        #expect(report.questions.map(\.prompt) == ["Хороший", "Хороший ввод"])
        #expect(report.questions.allSatisfy { $0.difficulty == .hard })
        #expect(report.questions[1].acceptedAnswers == ["Нью-Йорк", "NY"])
        #expect(report.summary == "Импортировано 2, пропущено 9")
        let reasons = report.skipped.map(\.message)
        #expect(reasons == [
            "Вопрос 2: неизвестный тип «true_false»",
            "Вопрос 3: пустой текст вопроса",
            "Вопрос 4: нужно ровно 4 варианта ответа, а пришло 3",
            "Вопрос 5: варианты ответа повторяются",
            "Вопрос 6: есть пустой вариант ответа",
            "Вопрос 7: correct_index должен быть от 0 до 3",
            "Вопрос 8: нет ни одного допустимого ответа в accepted_answers",
            "Вопрос 9: поля имеют неверный формат",
            "Вопрос 10: поля имеют неверный формат",
        ])
    }

    @Test("correct_index строкой принимается")
    func stringIndex() throws {
        let json = #"{"questions":[{"type":"image_choice","prompt":"Q","options":["А","Б","В","Г"],"correct_index":"3"}]}"#
        #expect(try ResponseParser.parse(json).questions.first?.correctIndex == 3)
    }

    @Test("Ссылки принимаются только с https://")
    func httpsOnly() throws {
        let json = """
        {"questions":[
          {"type":"image_choice","prompt":"Q1","options":["А","Б","В","Г"],"correct_index":0,"source_url":"http://example.com","media_link":"https://example.com/a"},
          {"type":"image_choice","prompt":"Q2","options":["А","Б","В","Г"],"correct_index":0,"source_url":"javascript:alert(1)","media_link":"ftp://x"}
        ]}
        """
        let report = try ResponseParser.parse(json)
        #expect(report.questions[0].sourceURL == nil)
        #expect(report.questions[0].mediaLinkHint == "https://example.com/a")
        #expect(report.questions[1].sourceURL == nil)
        #expect(report.questions[1].mediaLinkHint == nil)
        #expect(report.warnings == ["Ссылок без https:// отброшено: 3"])
    }

    @Test("Нехватка вопросов — предупреждение, не ошибка")
    func countMismatchIsWarning() throws {
        let json = #"{"questions":[{"type":"image_choice","prompt":"Q","options":["А","Б","В","Г"],"correct_index":0}]}"#
        let expected: [QuestionType: Int] = [.imageChoice: 2, .audioChoice: 1]
        let report = try ResponseParser.parse(json, expected: expected)
        #expect(report.questions.count == 1)
        #expect(report.warnings.first == "В ответе 1 вопрос вместо 3 — попросите Claude дописать недостающие или продолжите с этими")
        #expect(report.warnings.contains("«Картинка + 4 ответа»: 1 вместо 2"))
        #expect(report.warnings.contains("«Аудио + 4 ответа»: 0 вместо 1"))
    }

    @Test("Ошибки целиком: пусто, нет JSON, повреждён, нет questions, все вопросы битые")
    func fatalErrors() {
        #expect(throws: ImportError.empty) { try ResponseParser.parse("   \n") }
        #expect(throws: ImportError.noJSON) { try ResponseParser.parse("Извините, не могу помочь") }
        #expect(throws: ImportError.noQuestionsArray) { try ResponseParser.parse(#"{"version":1}"#) }
        #expect(throws: ImportError.noQuestionsArray) { try ResponseParser.parse(#"{"questions":"нет"}"#) }
        #expect(throws: ImportError.noValidQuestions(skipped: [SkippedQuestion(number: 1, reason: "не указан тип")])) {
            try ResponseParser.parse(#"{"questions":[{"prompt":"Q"}]}"#)
        }
        // Обрезанный ответ
        do {
            _ = try ResponseParser.parse(#"{"questions":[{"type":"image_choice","prompt":"Q"#)
            Issue.record("Ожидалась ошибка")
        } catch {
            guard case .invalidJSON = error else { Issue.record("Ожидался invalidJSON, а пришло \(error)"); return }
            #expect(error.message.contains("скопирован не полностью"))
        }
    }

    @Test("Замена: берётся вопрос нужного типа")
    func replacementPick() throws {
        let json = """
        {"questions":[
          {"type":"image_choice","prompt":"Не тот","options":["А","Б","В","Г"],"correct_index":0},
          {"type":"audio_choice","prompt":"Тот","options":["А","Б","В","Г"],"correct_index":1}
        ]}
        """
        let report = try ResponseParser.parse(json)
        #expect(try ClipboardClaudeGenerator.pickReplacement(from: report, type: .audioChoice).prompt == "Тот")
        #expect(throws: GeneratorError.replacementTypeMismatch(expected: .videoChoice, found: .imageChoice)) {
            try ClipboardClaudeGenerator.pickReplacement(from: report, type: .videoChoice)
        }
    }
}

@Suite("Генератор через буфер обмена")
struct ClipboardGeneratorTests {
    struct StubExchange: ClipboardExchange {
        let response: String
        func exchange(prompt: String, expectedCount: Int) async throws -> String { response }
    }

    @Test("Генератор собирает запрос и разбирает ответ")
    func generate() async throws {
        let generator = ClipboardClaudeGenerator(bridge: StubExchange(response: ResponseParserTests.example))
        let request = QuizRequest(topic: "Фильмы", subcategory: "Сериалы", targetCount: 1, difficulty: .easy,
                                  shares: [.imageChoice: 100])
        let report = try await generator.generate(request)
        #expect(report.questions.count == 1)
        // Просили 2 (запас для 1), пришёл 1 — предупреждение.
        #expect(report.warnings.first?.contains("вместо 2") == true)
    }
}
