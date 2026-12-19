import Foundation

/// Проверка вопроса в форме «Редактировать».
public enum QuestionValidator {
    /// Список проблем; пустой — вопрос можно сохранять. Проверяется нормализованный вопрос.
    public static func problems(_ draft: QuestionDraft) -> [String] {
        let draft = draft.normalized()
        var result: [String] = []
        if draft.prompt.isEmpty { result.append("Введите текст вопроса") }
        if draft.type.isChoice {
            if draft.options.count != 4 || draft.options.contains(where: \.isEmpty) {
                result.append("Заполните все 4 варианта")
            } else if Set(draft.options.map { $0.lowercased() }).count != 4 {
                result.append("Варианты не должны повторяться")
            }
            if !(0...3).contains(draft.correctIndex ?? -1) {
                result.append("Отметьте правильный вариант")
            }
        } else if draft.acceptedAnswers.isEmpty {
            result.append("Добавьте хотя бы один правильный ответ")
        }
        if let source = draft.sourceURL, !isHTTPS(source) {
            result.append("Ссылка на источник должна начинаться с https://")
        }
        if let link = draft.mediaLinkHint, !isHTTPS(link) {
            result.append("Ссылка-подсказка должна начинаться с https://")
        }
        return result
    }

    static func isHTTPS(_ value: String) -> Bool {
        var dropped = 0
        return ResponseParser.httpsOnly(value, dropped: &dropped) != nil
    }
}

public extension QuestionDraft {
    /// Обрезает пробелы, убирает пустые строки и поля, которые не относятся к типу вопроса.
    func normalized() -> QuestionDraft {
        var copy = self
        func clean(_ value: String?) -> String? {
            guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
            return trimmed
        }
        copy.prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if type.isChoice {
            // Ровно 4 слота, даже если пришло меньше: пустые подсветятся проверкой.
            var options = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            options = Array((options + Array(repeating: "", count: 4)).prefix(4))
            copy.options = options
            copy.acceptedAnswers = []
        } else {
            var seen = Set<String>()
            copy.acceptedAnswers = acceptedAnswers
                .compactMap { clean($0) }
                .filter { seen.insert($0.lowercased()).inserted }
            copy.options = []
            copy.correctIndex = nil
        }
        copy.fact = clean(fact)
        copy.sourceURL = clean(sourceURL)
        copy.mediaHint = clean(mediaHint)
        copy.mediaLinkHint = clean(mediaLinkHint)
        return copy
    }
}
