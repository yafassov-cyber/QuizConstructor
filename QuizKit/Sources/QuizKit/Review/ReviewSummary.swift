import Foundation

/// Снимок вопроса для логики экрана утверждения (без SwiftData).
public struct ReviewItem: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var type: QuestionType
    public var prompt: String
    public var isApproved: Bool
    public var hasAllMedia: Bool

    public init(id: UUID = UUID(), type: QuestionType, prompt: String, isApproved: Bool, hasAllMedia: Bool) {
        self.id = id
        self.type = type
        self.prompt = prompt
        self.isApproved = isApproved
        self.hasAllMedia = hasAllMedia
    }
}

/// Что делать по нажатию «Сохранить квиз».
public enum SaveDecision: Equatable, Sendable {
    /// Выбрано не M вопросов: подсказка «Выберите ещё 3» или «Снимите отметку с 2».
    case adjustSelection(String)
    /// У выбранных медиавопросов нет файлов: предупреждение со списком и «Сохранить всё равно».
    case confirmMissingMedia([ReviewItem])
    /// Можно сохранять.
    case save
}

/// Счётчики и проверки экрана утверждения.
public struct ReviewSummary: Sendable, Equatable {
    public struct TypeProgress: Sendable, Equatable {
        public var selected: Int
        public var target: Int
        public var available: Int
    }

    /// Сколько вопросов должно быть в квизе (M).
    public let target: Int
    public let selected: Int
    public let byType: [QuestionType: TypeProgress]
    public let missingMedia: [ReviewItem]

    public init(items: [ReviewItem], target: Int, targetByType: [QuestionType: Int]) {
        self.target = target
        self.selected = items.filter(\.isApproved).count
        var byType: [QuestionType: TypeProgress] = [:]
        for type in QuestionType.allCases {
            let ofType = items.filter { $0.type == type }
            byType[type] = TypeProgress(selected: ofType.filter(\.isApproved).count,
                                        target: targetByType[type] ?? 0,
                                        available: ofType.count)
        }
        self.byType = byType
        self.missingMedia = items.filter { $0.isApproved && !$0.hasAllMedia }
    }

    /// «Выбрано X из M»
    public var counterText: String { "Выбрано \(selected) из \(target)" }

    /// «Выберите ещё 3» / «Снимите отметку с 2» / `nil`, если выбрано ровно M.
    public var selectionHint: String? {
        if selected < target { return "Выберите ещё \(target - selected)" }
        if selected > target { return "Снимите отметку с \(selected - target)" }
        return nil
    }

    /// «Картинка + 4 ответа: выбрано 7 из 9»
    public func typeHint(for type: QuestionType) -> String {
        let progress = byType[type] ?? TypeProgress(selected: 0, target: 0, available: 0)
        return "\(type.title): выбрано \(progress.selected) из \(progress.target)"
    }

    /// Типы, которые стоит показывать в подсказке распределения: заказанные или уже выбранные.
    public var relevantTypes: [QuestionType] {
        QuestionType.allCases.filter { (byType[$0]?.target ?? 0) > 0 || (byType[$0]?.selected ?? 0) > 0 }
    }

    public var saveDecision: SaveDecision {
        if let hint = selectionHint { return .adjustSelection(hint) }
        if !missingMedia.isEmpty { return .confirmMissingMedia(missingMedia) }
        return .save
    }

    /// Фильтр списка: по типу и «Только с недостающими медиа».
    public static func filter(_ items: [ReviewItem], type: QuestionType?, onlyMissingMedia: Bool) -> [ReviewItem] {
        items.filter { item in
            (type == nil || item.type == type) && (!onlyMissingMedia || !item.hasAllMedia)
        }
    }

    /// Количество по типам для чипов фильтра.
    public static func counts(_ items: [ReviewItem]) -> [QuestionType: Int] {
        var result = Dictionary(uniqueKeysWithValues: QuestionType.allCases.map { ($0, 0) })
        for item in items { result[item.type, default: 0] += 1 }
        return result
    }
}
