import Foundation

/// Ссылка на медиафайл вопроса во время игры.
public struct MediaRef: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var kind: MediaKind
    public var slot: Int
    public var clipStart: Double?
    public var clipEnd: Double?

    public init(id: UUID, kind: MediaKind, slot: Int, clipStart: Double? = nil, clipEnd: Double? = nil) {
        self.id = id
        self.kind = kind
        self.slot = slot
        self.clipStart = clipStart
        self.clipEnd = clipEnd
    }

    public var clip: ClipRange? {
        guard let clipStart, let clipEnd else { return nil }
        return ClipRange(start: clipStart, end: clipEnd)
    }
}

/// Вопрос в игре: снимок без SwiftData.
public struct GameQuestion: Sendable, Hashable, Identifiable {
    public var id: UUID
    public var draft: QuestionDraft
    public var media: [MediaRef]

    public init(id: UUID = UUID(), draft: QuestionDraft, media: [MediaRef] = []) {
        self.id = id
        self.draft = draft
        self.media = media.sorted { $0.slot < $1.slot }
    }

    public func media(inSlot slot: Int) -> MediaRef? { media.first { $0.slot == slot } }

    /// Ответ для ведущего и экрана зала: «B — Клиника» или «Хаус».
    public var answerText: String {
        if draft.type.isChoice, let index = draft.correctIndex, draft.options.indices.contains(index) {
            return "\(Self.letters[index]) — \(draft.options[index])"
        }
        return draft.acceptedAnswers.first ?? "—"
    }

    public static let letters = ["A", "B", "C", "D"]
}

public struct TeamScore: Sendable, Hashable, Identifiable, Codable {
    public var id: UUID
    public var name: String
    public var score: Double

    public init(id: UUID = UUID(), name: String, score: Double = 0) {
        self.id = id
        self.name = name
        self.score = score
    }

    /// «3» или «2,5»
    public var scoreText: String {
        score == score.rounded() ? String(Int(score)) : String(format: "%.1f", score).replacingOccurrences(of: ".", with: ",")
    }
}

#if canImport(SwiftData)
public extension GameQuestion {
    init(_ question: Question) {
        self.init(
            id: question.id,
            draft: question.draft,
            media: question.media.map {
                MediaRef(id: $0.id, kind: $0.kind, slot: $0.slot, clipStart: $0.clipStart, clipEnd: $0.clipEnd)
            }
        )
    }
}
#endif
