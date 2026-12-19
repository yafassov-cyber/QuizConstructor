import Foundation

/// Тип вопроса. Новые типы (верно/неверно, хронология и т. п.) добавляются сюда:
/// всё, что зависит от типа, перечислено в `switch` без `default`, и компилятор подскажет, что дописать.
public enum QuestionType: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case fourImages      // 01 Четыре картинки
    case imageChoice     // 02 Картинка + 4 ответа
    case imageInput      // 03 Картинка + ввод ответа
    case audioChoice     // 04 Аудио + 4 ответа
    case videoChoice     // 05 Видео + 4 ответа

    public var id: String { rawValue }

    /// Имя типа в JSON-обмене с Claude.
    public var wireName: String {
        switch self {
        case .fourImages: "four_images"
        case .imageChoice: "image_choice"
        case .imageInput: "image_input"
        case .audioChoice: "audio_choice"
        case .videoChoice: "video_choice"
        }
    }

    public init?(wireName: String) {
        let normalized = wireName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let match = QuestionType.allCases.first(where: { $0.wireName == normalized }) else { return nil }
        self = match
    }

    /// Порядковый номер для меток «01»…«05».
    public var number: String {
        let index = QuestionType.allCases.firstIndex(of: self)! + 1
        return index < 10 ? "0\(index)" : "\(index)"
    }

    /// Название для интерфейса и отчётов.
    public var title: String {
        switch self {
        case .fourImages: "Четыре картинки"
        case .imageChoice: "Картинка + 4 ответа"
        case .imageInput: "Картинка + ввод ответа"
        case .audioChoice: "Аудио + 4 ответа"
        case .videoChoice: "Видео + 4 ответа"
        }
    }

    /// Описание для запроса к Claude.
    public var promptDescription: String {
        switch self {
        case .fourImages: "вопрос + 4 картинки, выбрать верную"
        case .imageChoice: "картинка + 4 текстовых ответа"
        case .imageInput: "картинка + ответ вводится текстом"
        case .audioChoice: "аудиофрагмент + 4 ответа"
        case .videoChoice: "видеофрагмент + 4 ответа"
        }
    }

    /// Вопрос с выбором из 4 вариантов (иначе — ввод текста).
    public var isChoice: Bool {
        switch self {
        case .fourImages, .imageChoice, .audioChoice, .videoChoice: true
        case .imageInput: false
        }
    }

    /// Какое медиа нужно вопросу.
    public var mediaKind: MediaKind {
        switch self {
        case .fourImages, .imageChoice, .imageInput: .image
        case .audioChoice: .audio
        case .videoChoice: .video
        }
    }

    /// Сколько медиаслотов у вопроса.
    public var mediaSlots: Int {
        switch self {
        case .fourImages: 4
        case .imageChoice, .imageInput, .audioChoice, .videoChoice: 1
        }
    }
}

public enum Difficulty: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case easy, medium, hard

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .easy: "Лёгкий"
        case .medium: "Средний"
        case .hard: "Сложный"
        }
    }

    /// Сколько делений закрашено в индикаторе (1–3).
    public var level: Int {
        switch self {
        case .easy: 1
        case .medium: 2
        case .hard: 3
        }
    }

    /// Подсказка сложности для запроса к Claude.
    public var promptHint: String {
        switch self {
        case .easy: "известные факты, которые знает большинство"
        case .medium: "нужно хорошо знать тему"
        case .hard: "детали для знатоков, но без узкоспециальных мелочей"
        }
    }
}

public enum QuizStatus: String, Codable, CaseIterable, Sendable, Hashable {
    case draft, reviewing, ready

    public var title: String {
        switch self {
        case .draft: "Черновик"
        case .reviewing: "Утверждение"
        case .ready: "Готов"
        }
    }
}

public enum MediaKind: String, Codable, CaseIterable, Sendable, Hashable {
    case image, audio, video
}
