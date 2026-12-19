#if canImport(SwiftData)
import Foundation

public extension Question {
    var reviewItem: ReviewItem {
        ReviewItem(id: id, type: type, prompt: prompt, isApproved: isApproved, hasAllMedia: hasAllMedia)
    }

    /// Медиа в слоте (для «Четырёх картинок» слоты 0…3, иначе 0).
    func media(inSlot slot: Int) -> MediaAsset? {
        media.first { $0.slot == slot }
    }
}

public extension Quiz {
    var reviewItems: [ReviewItem] { sortedQuestions.map(\.reviewItem) }

    var reviewSummary: ReviewSummary {
        ReviewSummary(items: reviewItems, target: targetCount, targetByType: request.targetByType)
    }
}
#endif
