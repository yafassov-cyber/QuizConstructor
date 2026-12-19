import Foundation

/// Собирает текст запроса, который автор вставляет в Claude.
public enum PromptBuilder {
    public static func build(_ request: QuizRequest) -> String {
        let counts = request.reserveByType
        let distribution = QuestionType.allCases
            .map { "- \($0.wireName) (\($0.promptDescription)): \(counts[$0] ?? 0)" }
            .joined(separator: "\n")

        return """
        Ты — редактор интеллектуальных квизов. Составь вопросы на русском языке.

        Тема: \(request.topic)
        Подкатегория: \(request.subcategory)
        Сложность: \(request.difficulty.title.lowercased()) — \(request.difficulty.promptHint)
        Всего вопросов: \(request.reserve)
        Распределение по типам:
        \(distribution)

        \(rules)

        Схема:
        \(schemaExample(topic: request.topic, subcategory: request.subcategory, difficulty: request.difficulty))
        """
    }

    /// Короткий запрос на замену одного вопроса (кнопка «Заменить»).
    public static func buildReplacement(
        for question: QuestionDraft,
        request: QuizRequest,
        existingPrompts: [String]
    ) -> String {
        let avoid = existingPrompts.map { "- \($0)" }.joined(separator: "\n")
        return """
        Ты — редактор интеллектуальных квизов. Составь 1 вопрос типа \(question.type.wireName) (\(question.type.promptDescription)) на русском языке взамен этого: «\(question.prompt)».

        Тема: \(request.topic)
        Подкатегория: \(request.subcategory)
        Сложность: \(question.difficulty.title.lowercased()) — \(question.difficulty.promptHint)

        Не повторяй эти вопросы квиза:
        \(avoid.isEmpty ? "- (других вопросов пока нет)" : avoid)

        \(rules)

        Схема (в массиве questions — ровно 1 вопрос):
        \(schemaExample(topic: request.topic, subcategory: request.subcategory, difficulty: question.difficulty))
        """
    }

    static let rules = """
    Правила:
    1. Проверяй факты; если можешь искать в интернете — сверься с источником и укажи его в source_url.
    2. Неправильные варианты должны быть правдоподобными, одной категории с правильным.
    3. Вопросы не повторяются и не подсказывают ответы друг другу.
    4. Для вопросов с медиа опиши в media_hint, какую картинку, звук или видео нужно приложить (конкретно: какой кадр, какая сцена, какой фрагмент, секунды). Если знаешь надёжную ссылку — укажи в media_link.
    5. Для four_images в options — короткие описания четырёх картинок, correct_index — верная.
    6. Для image_input в accepted_answers — правильный ответ и допустимые варианты написания.
    7. Ответь ТОЛЬКО валидным JSON по схеме ниже, без пояснений до и после.
    """

    /// Пример JSON, который видит Claude. Тема и сложность подставляются из запроса,
    /// чтобы Claude не копировал чужие значения.
    static func schemaExample(topic: String, subcategory: String, difficulty: Difficulty) -> String {
        """
        {
          "version": 1,
          "topic": \(jsonString(topic)),
          "subcategory": \(jsonString(subcategory)),
          "difficulty": "\(difficulty.rawValue)",
          "questions": [
            {
              "type": "image_choice",
              "prompt": "Текст вопроса",
              "options": ["Вариант A", "Вариант B", "Вариант C", "Вариант D"],
              "correct_index": 1,
              "accepted_answers": [],
              "fact": "Короткое пояснение к ответу",
              "source_url": "https://…",
              "media_hint": "Что приложить: какой кадр, сцена или фрагмент",
              "media_link": null
            },
            {
              "type": "image_input",
              "prompt": "Текст вопроса",
              "options": [],
              "correct_index": null,
              "accepted_answers": ["Правильный ответ", "Другое допустимое написание"],
              "fact": "Короткое пояснение к ответу",
              "source_url": null,
              "media_hint": "Что приложить",
              "media_link": null
            }
          ]
        }
        """
    }

    static func jsonString(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": escaped += "\\\""
            case "\\": escaped += "\\\\"
            case "\n": escaped += "\\n"
            case "\r": escaped += "\\r"
            case "\t": escaped += "\\t"
            default:
                if scalar.value < 0x20 {
                    escaped += String(format: "\\u%04x", scalar.value)
                } else {
                    escaped.unicodeScalars.append(scalar)
                }
            }
        }
        return "\"\(escaped)\""
    }
}
