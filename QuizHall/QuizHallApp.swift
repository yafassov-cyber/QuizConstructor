import SwiftUI
import QuizKit

@main
struct QuizHallApp: App {
    init() {
        QZFont.registerAll()
    }

    var body: some Scene {
        WindowGroup {
            HallRootView()
        }
    }
}
