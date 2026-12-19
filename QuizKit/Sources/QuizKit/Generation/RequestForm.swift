import Foundation

/// Поля формы запроса в порядке сверху вниз (по нему выбирается первое ошибочное поле).
public enum RequestField: Int, CaseIterable, Sendable, Hashable, Comparable {
    case topic, subcategory, count, shares

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Сырые значения формы «Шаг 1» и их проверка. Чистая логика без UI.
public struct RequestForm: Sendable, Hashable {
    public static let topicLength = 2...60
    public static let subcategoryLength = 2...80
    public static let shareStep = 5

    public var topic: String
    public var subcategory: String
    public var countText: String
    public var difficulty: Difficulty
    public var shares: [QuestionType: Int]

    public init(
        topic: String = "",
        subcategory: String = "",
        countText: String = "30",
        difficulty: Difficulty = .medium,
        shares: [QuestionType: Int] = RequestForm.equalShares
    ) {
        self.topic = topic
        self.subcategory = subcategory
        self.countText = countText
        self.difficulty = difficulty
        self.shares = shares
    }

    /// «Поровну»: всем по 20%.
    public static var equalShares: [QuestionType: Int] {
        let each = 100 / QuestionType.allCases.count
        return Dictionary(uniqueKeysWithValues: QuestionType.allCases.map { ($0, each) })
    }

    public var trimmedTopic: String { topic.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var trimmedSubcategory: String { subcategory.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var sharesSum: Int { QuestionType.allCases.reduce(0) { $0 + (shares[$1] ?? 0) } }

    /// Количество, если оно корректно (целое 1...50).
    public var count: Int? {
        guard case .valid(let value) = countState else { return nil }
        return value
    }

    enum CountState: Equatable { case valid(Int), tooMany, invalid }

    var countState: CountState {
        let text = countText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.allSatisfy(\.isASCIIDigitOrSign) else { return .invalid }
        if let value = Int(text) {
            if value > QuizRequest.countRange.upperBound { return .tooMany }
            if value < QuizRequest.countRange.lowerBound { return .invalid }
            return .valid(value)
        }
        // Цифр больше, чем влезает в Int, — значит число заведомо больше 50.
        return text.allSatisfy(\.isASCIIDigit) ? .tooMany : .invalid
    }

    /// Ошибка для поля или `nil`.
    public func error(for field: RequestField) -> String? {
        switch field {
        case .topic:
            return Self.topicLength.contains(trimmedTopic.count) ? nil : "Укажите тему: от 2 до 60 символов"
        case .subcategory:
            return Self.subcategoryLength.contains(trimmedSubcategory.count) ? nil : "Укажите подкатегорию: от 2 до 80 символов"
        case .count:
            switch countState {
            case .valid: return nil
            case .tooMany: return "Количество вопросов должно быть не более 50"
            case .invalid: return "Укажите от 1 до 50 вопросов"
            }
        case .shares:
            return sharesSum == 100 ? nil : "Сумма должна быть ровно 100%"
        }
    }

    /// Все ошибки по полям.
    public var errors: [RequestField: String] {
        var result: [RequestField: String] = [:]
        for field in RequestField.allCases { result[field] = error(for: field) }
        return result
    }

    /// Первое сверху поле с ошибкой — на него переводится фокус.
    public var firstInvalidField: RequestField? {
        RequestField.allCases.first { error(for: $0) != nil }
    }

    /// Готовый запрос, если ошибок нет.
    public func makeRequest() -> QuizRequest? {
        guard firstInvalidField == nil, let count else { return nil }
        return QuizRequest(topic: trimmedTopic, subcategory: trimmedSubcategory, targetCount: count,
                           difficulty: difficulty, shares: shares)
    }

    /// Пересчёт процентов в штуки «на лету» (для подписей у слайдеров).
    /// Пока количество некорректно, возвращает нули.
    public var countsByType: [QuestionType: Int] {
        distribute(total: count ?? 0, shares: shares)
    }

    /// Подсказка под кнопкой «Сгенерировать вопросы».
    public var reserveHint: String? {
        guard let count else { return nil }
        return "Claude подготовит \(reserveCount(for: count)) \(Plural.questions(reserveCount(for: count))) с запасом — вы отберёте \(count)"
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
    var isASCIIDigitOrSign: Bool { isASCIIDigit || self == "-" || self == "+" }
}
