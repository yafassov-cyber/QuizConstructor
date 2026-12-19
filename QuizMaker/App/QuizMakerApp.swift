import SwiftUI
import SwiftData
import QuizKit

@main
struct QuizMakerApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    init() {
        QZFont.registerAll()
    }

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .qzScreenBackground()
                .tint(QZColor.accent)
        }
        .modelContainer(for: QuizSchema.models)
        #if os(macOS)
        .defaultSize(width: 1180, height: 820)
        #endif

        #if os(macOS)
        // Экран зала на Mac — отдельное окно: перетащите его на телевизор (HDMI или AirPlay) и разверните.
        Window("Экран зала", id: HallWindow.id) {
            HallRootView()
                .frame(minWidth: 640, minHeight: 360)
        }
        .defaultSize(width: 1280, height: 720)
        .windowResizability(.contentMinSize)
        #endif
    }
}

enum HallWindow {
    static let id = "hall"
}
