import Foundation
import QuizKit

/// Экраны внутри навигации библиотеки.
enum Route: Hashable {
    case builder
    case exchange(Quiz)
    case review(Quiz)
    case play(Quiz)
}
