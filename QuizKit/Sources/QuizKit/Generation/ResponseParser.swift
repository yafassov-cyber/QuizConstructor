import Foundation

/// Ошибка, из-за которой ответ нельзя импортировать целиком.
public enum ImportError: Error, Equatable, Sendable {
    case empty
    case noJSON
    case invalidJSON(String)
    case noQuestionsArray
    case noValidQuestions(skipped: [SkippedQuestion])

    /// Понятный текст: что не так и что сделать.
    public var message: String {
        switch self {
        case .empty:
            "Ответ пустой. Скопируйте ответ Claude целиком и вставьте его сюда."
        case .noJSON:
            "В тексте нет JSON. Убедитесь, что скопировали ответ Claude целиком, или попросите Claude ответить только JSON."
        case .invalidJSON(let details):
            "JSON повреждён (\(details)). Возможно, ответ скопирован не полностью — скопируйте его ещё раз или попросите Claude повторить ответ."
        case .noQuestionsArray:
            "В ответе нет списка questions. Попросите Claude ответить строго по схеме из запроса."
        case .noValidQuestions(let skipped):
            "Ни один вопрос не прошёл проверку (\(skipped.count) пропущено). Попросите Claude ответить строго по схеме из запроса."
        }
    }
}

/// Вопрос, пропущенный при импорте, и причина.
public struct SkippedQuestion: Sendable, Hashable {
    /// Номер вопроса в ответе, с 1.
    public var number: Int
    public var reason: String

    public init(number: Int, reason: String) {
        self.number = number
        self.reason = reason
    }

    public var message: String { "Вопрос \(number): \(reason)" }
}

/// Итог импорта ответа Claude.
public struct ImportReport: Sendable, Hashable {
    public var questions: [QuestionDraft]
    public var skipped: [SkippedQuestion]
    /// Предупреждения: не мешают продолжить.
    public var warnings: [String]

    public init(questions: [QuestionDraft], skipped: [SkippedQuestion] = [], warnings: [String] = []) {
        self.questions = questions
        self.skipped = skipped
        self.warnings = warnings
    }

    /// «Импортировано 43, пропущено 2»
    public var summary: String {
        skipped.isEmpty
            ? "Импортировано \(questions.count)"
            : "Импортировано \(questions.count), пропущено \(skipped.count)"
    }

    public var countsByType: [QuestionType: Int] {
        var result = Dictionary(uniqueKeysWithValues: QuestionType.allCases.map { ($0, 0) })
        for question in questions { result[question.type, default: 0] += 1 }
        return result
    }
}

/// Извлекает, декодирует и проверяет JSON из ответа Claude.
public enum ResponseParser {

    /// - Parameters:
    ///   - text: ответ Claude как есть (можно с пояснениями и блоком ```json).
    ///   - expected: что заказывали; нужен для предупреждений о количестве. `nil` — без сверки.
    ///   - fallbackDifficulty: сложность, если в ответе её нет.
    public static func parse(_ text: String, expected: [QuestionType: Int]? = nil,
                             fallbackDifficulty: Difficulty = .medium) throws(ImportError) -> ImportReport {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .empty }
        guard let json = extractJSON(from: trimmed) else { throw .noJSON }

        let root: RawResponse
        do {
            root = try JSONDecoder().decode(RawResponse.self, from: Data(json.utf8))
        } catch let error as DecodingError {
            if case .keyNotFound(let key, _) = error, key.stringValue == "questions" { throw .noQuestionsArray }
            if case .typeMismatch(_, let context) = error, context.codingPath.first?.stringValue == "questions" {
                throw .noQuestionsArray
            }
            throw .invalidJSON(describe(error))
        } catch {
            throw .invalidJSON("не удалось прочитать")
        }

        let difficulty = root.difficulty.flatMap { Difficulty(rawValue: $0.lowercased()) } ?? fallbackDifficulty
        var questions: [QuestionDraft] = []
        var skipped: [SkippedQuestion] = []
        var droppedLinks = 0

        for (offset, item) in root.questions.enumerated() {
            let number = offset + 1
            guard let raw = item.value else {
                skipped.append(SkippedQuestion(number: number, reason: "поля имеют неверный формат"))
                continue
            }
            switch validate(raw, difficulty: difficulty) {
            case .success(let result):
                questions.append(result.draft)
                droppedLinks += result.droppedLinks
            case .failure(let reason):
                skipped.append(SkippedQuestion(number: number, reason: reason.text))
            }
        }

        guard !questions.isEmpty else { throw .noValidQuestions(skipped: skipped) }

        var warnings: [String] = []
        if let expected {
            warnings += countWarnings(questions: questions, expected: expected)
        }
        if droppedLinks > 0 {
            warnings.append("Ссылок без https:// отброшено: \(droppedLinks)")
        }
        return ImportReport(questions: questions, skipped: skipped, warnings: warnings)
    }

    // MARK: - Извлечение JSON

    /// Достаёт JSON из ответа: из блока ```json … ``` (или просто ``` … ```),
    /// иначе — от первой «{» до парной ей «}».
    public static func extractJSON(from text: String) -> String? {
        if let fenced = fencedBlock(in: text) { return fenced }
        return balancedObject(in: text)
    }

    private static func fencedBlock(in text: String) -> String? {
        var searchStart = text.startIndex
        while let open = text.range(of: "```", range: searchStart..<text.endIndex) {
            // Пропускаем метку языка (json, JSON) до конца строки.
            let afterFence = open.upperBound
            let lineEnd = text[afterFence...].firstIndex(of: "\n") ?? text.endIndex
            let label = text[afterFence..<lineEnd].trimmingCharacters(in: .whitespaces).lowercased()
            guard label.isEmpty || label == "json" else {
                searchStart = afterFence
                continue
            }
            let bodyStart = lineEnd < text.endIndex ? text.index(after: lineEnd) : lineEnd
            let close = text.range(of: "```", range: bodyStart..<text.endIndex)
            let body = text[bodyStart..<(close?.lowerBound ?? text.endIndex)]
            if let object = balancedObject(in: String(body)) { return object }
            guard let close else { return nil }
            searchStart = close.upperBound
        }
        return nil
    }

    /// Первая «{» и парная ей «}» с учётом строк и экранирования.
    /// Если пары нет (ответ обрезан), возвращает хвост — декодер сообщит, что JSON повреждён.
    private static func balancedObject(in text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var index = start
        while index < text.endIndex {
            let char = text[index]
            if inString {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "{": depth += 1
                case "}":
                    depth -= 1
                    if depth == 0 { return String(text[start...index]) }
                default: break
                }
            }
            index = text.index(after: index)
        }
        return String(text[start...])
    }

    // MARK: - Проверка вопроса

    struct ValidationResult {
        var draft: QuestionDraft
        var droppedLinks: Int
    }

    struct Reason: Error {
        var text: String
        init(_ text: String) { self.text = text }
    }

    static func validate(_ raw: RawQuestion, difficulty: Difficulty) -> Result<ValidationResult, Reason> {
        guard let typeName = raw.type, !typeName.trimmingCharacters(in: .whitespaces).isEmpty else {
            return .failure(Reason("не указан тип"))
        }
        guard let type = QuestionType(wireName: typeName) else {
            return .failure(Reason("неизвестный тип «\(typeName)»"))
        }
        let prompt = clean(raw.prompt)
        guard let prompt else { return .failure(Reason("пустой текст вопроса")) }

        var options: [String] = []
        var correctIndex: Int?
        var accepted: [String] = []

        if type.isChoice {
            let rawOptions = raw.options ?? []
            guard rawOptions.count == 4 else {
                return .failure(Reason("нужно ровно 4 варианта ответа, а пришло \(rawOptions.count)"))
            }
            let cleaned = rawOptions.map { clean($0) }
            guard cleaned.allSatisfy({ $0 != nil }) else { return .failure(Reason("есть пустой вариант ответа")) }
            options = cleaned.compactMap { $0 }
            guard Set(options.map { $0.lowercased() }).count == 4 else {
                return .failure(Reason("варианты ответа повторяются"))
            }
            guard let index = raw.correctIndex, (0...3).contains(index) else {
                return .failure(Reason("correct_index должен быть от 0 до 3"))
            }
            correctIndex = index
        } else {
            accepted = (raw.acceptedAnswers ?? []).compactMap { clean($0) }
            guard !accepted.isEmpty else { return .failure(Reason("нет ни одного допустимого ответа в accepted_answers")) }
            // Убираем повторы, сохраняя порядок.
            var seen = Set<String>()
            accepted = accepted.filter { seen.insert($0.lowercased()).inserted }
        }

        var dropped = 0
        let source = httpsOnly(raw.sourceURL, dropped: &dropped)
        let mediaLink = httpsOnly(raw.mediaLink, dropped: &dropped)

        let draft = QuestionDraft(
            type: type,
            difficulty: difficulty,
            prompt: prompt,
            options: options,
            correctIndex: correctIndex,
            acceptedAnswers: accepted,
            fact: clean(raw.fact),
            sourceURL: source,
            mediaHint: clean(raw.mediaHint),
            mediaLinkHint: mediaLink
        )
        return .success(ValidationResult(draft: draft, droppedLinks: dropped))
    }

    static func clean(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Принимает только ссылки со схемой https:// и хостом.
    static func httpsOnly(_ value: String?, dropped: inout Int) -> String? {
        guard let value = clean(value) else { return nil }
        if let url = URL(string: value), url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty {
            return value
        }
        // Ссылки с кириллицей в пути URL(string:) может не принять — пробуем закодировать.
        if value.lowercased().hasPrefix("https://"),
           let encoded = value.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed.union(["#"])),
           let url = URL(string: encoded), let host = url.host, !host.isEmpty {
            return value
        }
        dropped += 1
        return nil
    }

    // MARK: - Предупреждения о количестве

    static func countWarnings(questions: [QuestionDraft], expected: [QuestionType: Int]) -> [String] {
        var warnings: [String] = []
        let expectedTotal = expected.values.reduce(0, +)
        if questions.count < expectedTotal {
            warnings.append("В ответе \(questions.count) \(Plural.questions(questions.count)) вместо \(expectedTotal) — попросите Claude дописать недостающие или продолжите с этими")
        } else if questions.count > expectedTotal {
            warnings.append("В ответе \(questions.count) \(Plural.questions(questions.count)) вместо \(expectedTotal) — лишние можно не утверждать")
        }
        var actual: [QuestionType: Int] = [:]
        for question in questions { actual[question.type, default: 0] += 1 }
        for type in QuestionType.allCases {
            let want = expected[type] ?? 0, got = actual[type] ?? 0
            if want != got {
                warnings.append("«\(type.title)»: \(got) вместо \(want)")
            }
        }
        return warnings
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .dataCorrupted: "синтаксическая ошибка"
        case .keyNotFound(let key, _): "нет поля \(key.stringValue)"
        case .typeMismatch(_, let context): "неверный тип поля \(context.codingPath.map(\.stringValue).joined(separator: "."))"
        case .valueNotFound(_, let context): "пустое поле \(context.codingPath.map(\.stringValue).joined(separator: "."))"
        @unknown default: "неизвестная ошибка"
        }
    }
}

// MARK: - Сырые структуры ответа

struct RawResponse: Decodable {
    var version: Int?
    var topic: String?
    var subcategory: String?
    var difficulty: String?
    var questions: [Failable<RawQuestion>]
}

struct RawQuestion: Decodable {
    var type: String?
    var prompt: String?
    var options: [String]?
    var correctIndex: Int?
    var acceptedAnswers: [String]?
    var fact: String?
    var sourceURL: String?
    var mediaHint: String?
    var mediaLink: String?

    enum CodingKeys: String, CodingKey {
        case type, prompt, options, fact
        case correctIndex = "correct_index"
        case acceptedAnswers = "accepted_answers"
        case sourceURL = "source_url"
        case mediaHint = "media_hint"
        case mediaLink = "media_link"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        prompt = try c.decodeIfPresent(String.self, forKey: .prompt)
        options = try c.decodeIfPresent([String].self, forKey: .options)
        // Claude иногда присылает индекс строкой: "1".
        if let int = try? c.decodeIfPresent(Int.self, forKey: .correctIndex) {
            correctIndex = int
        } else if let string = try? c.decodeIfPresent(String.self, forKey: .correctIndex) {
            correctIndex = Int(string.trimmingCharacters(in: .whitespaces))
        }
        acceptedAnswers = try c.decodeIfPresent([String].self, forKey: .acceptedAnswers)
        fact = try c.decodeIfPresent(String.self, forKey: .fact)
        sourceURL = try c.decodeIfPresent(String.self, forKey: .sourceURL)
        mediaHint = try c.decodeIfPresent(String.self, forKey: .mediaHint)
        mediaLink = try c.decodeIfPresent(String.self, forKey: .mediaLink)
    }
}

/// Элемент массива, который не роняет декодирование всего массива.
struct Failable<T: Decodable>: Decodable {
    var value: T?
    init(from decoder: any Decoder) throws {
        value = try? T(from: decoder)
    }
}
