import Foundation

/// Проверка текстового ответа (тип «Картинка + ввод ответа»).
public enum AnswerChecker {
    /// Верен ли ответ: точное совпадение после нормализации с любым из допустимых
    /// или расстояние Левенштейна ≤ 1 для ответов до 6 символов и ≤ 2 для более длинных.
    public static func isCorrect(_ answer: String, accepted: [String]) -> Bool {
        let given = normalize(answer)
        guard !given.isEmpty else { return false }
        for candidate in accepted {
            let target = normalize(candidate)
            guard !target.isEmpty else { continue }
            if given == target { return true }
            let tolerance = target.count <= 6 ? 1 : 2
            if abs(given.count - target.count) <= tolerance,
               levenshtein(given, target, limit: tolerance) <= tolerance {
                return true
            }
        }
        return false
    }

    /// Нижний регистр, «ё» → «е», без пунктуации и лишних пробелов.
    public static func normalize(_ text: String) -> String {
        let lowered = text.lowercased().replacingOccurrences(of: "ё", with: "е")
        var result = ""
        var pendingSpace = false
        for scalar in lowered.unicodeScalars {
            if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                if pendingSpace && !result.isEmpty { result.append(" ") }
                pendingSpace = false
                result.unicodeScalars.append(scalar)
            } else {
                // Пробелы, пунктуация, дефисы, кавычки — разделители слов.
                pendingSpace = true
            }
        }
        return result
    }

    /// Расстояние Левенштейна по символам. Если оно заведомо больше `limit`, возвращает `limit + 1`.
    public static func levenshtein(_ a: String, _ b: String, limit: Int = .max) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        var current = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            var rowMin = current[0]
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
                rowMin = min(rowMin, current[j])
            }
            if limit != .max && rowMin > limit { return limit + 1 }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}
