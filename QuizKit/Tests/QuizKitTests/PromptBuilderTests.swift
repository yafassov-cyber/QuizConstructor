import Testing
@testable import QuizKit

@Suite("Сборка запроса")
struct PromptBuilderTests {
    let request = QuizRequest(
        topic: "Фильмы",
        subcategory: "Сериалы 2000-х",
        targetCount: 30,
        difficulty: .medium,
        shares: [.fourImages: 20, .imageChoice: 30, .imageInput: 10, .audioChoice: 20, .videoChoice: 20]
    )

    @Test("Подставляет тему, сложность, запас и распределение")
    func build() {
        let prompt = PromptBuilder.build(request)
        #expect(prompt.hasPrefix("Ты — редактор интеллектуальных квизов. Составь вопросы на русском языке."))
        #expect(prompt.contains("Тема: Фильмы\n"))
        #expect(prompt.contains("Подкатегория: Сериалы 2000-х\n"))
        #expect(prompt.contains("Сложность: средний — нужно хорошо знать тему"))
        #expect(prompt.contains("Всего вопросов: 45\n"))
        // 45 при (20, 30, 10, 20, 20) → 9; 13,5→14; 4,5→4; 9; 9 (сумма 45)
        #expect(prompt.contains("- four_images (вопрос + 4 картинки, выбрать верную): 9"))
        #expect(prompt.contains("- image_choice (картинка + 4 текстовых ответа): 14"))
        #expect(prompt.contains("- image_input (картинка + ответ вводится текстом): 4"))
        #expect(prompt.contains("- audio_choice (аудиофрагмент + 4 ответа): 9"))
        #expect(prompt.contains("- video_choice (видеофрагмент + 4 ответа): 9"))
        #expect(prompt.contains("7. Ответь ТОЛЬКО валидным JSON по схеме ниже, без пояснений до и после."))
        #expect(prompt.contains("Схема:\n{"))
    }

    @Test("Пример схемы — валидный JSON, который проходит наш же парсер")
    func schemaIsParsable() throws {
        let schema = PromptBuilder.schemaExample(topic: "Тема \"в кавычках\"", subcategory: "Под\\категория", difficulty: .hard)
        let report = try ResponseParser.parse(schema)
        #expect(report.questions.count == 2)
        #expect(report.questions.allSatisfy { $0.difficulty == .hard })
    }

    @Test("Запрос на замену называет тип, вопрос и список, который нельзя повторять")
    func replacement() {
        let question = QuestionDraft(type: .audioChoice, difficulty: .easy, prompt: "Из какого сериала эта заставка?",
                                     options: ["А", "Б", "В", "Г"], correctIndex: 0)
        let prompt = PromptBuilder.buildReplacement(for: question, request: request,
                                                    existingPrompts: ["Вопрос один", "Вопрос два"])
        #expect(prompt.contains("Составь 1 вопрос типа audio_choice"))
        #expect(prompt.contains("взамен этого: «Из какого сериала эта заставка?»"))
        #expect(prompt.contains("- Вопрос один\n- Вопрос два"))
        #expect(prompt.contains("Сложность: лёгкий — известные факты, которые знает большинство"))
    }
}
