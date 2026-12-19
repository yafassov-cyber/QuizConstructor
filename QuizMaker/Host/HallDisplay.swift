import SwiftUI
import QuizKit
#if canImport(UIKit)
import UIKit
#endif

/// Связь между пультом и экраном зала на внешнем дисплее (HDMI, AirPlay) или в отдельном окне на Mac.
@MainActor
@Observable
final class HallDisplayHub {
    static let shared = HallDisplayHub()

    /// Игра, которую показывает экран зала.
    var session: GameSession?
    /// Подключён ли внешний дисплей (iPhone/iPad).
    var isExternalDisplayConnected = false

    private init() {}
}

/// Содержимое экрана зала: идущая игра или заставка.
struct HallRootView: View {
    private let hub = HallDisplayHub.shared

    var body: some View {
        Group {
            if let session = hub.session {
                HallScreenView(state: session.hallState, media: session.mediaContext)
            } else {
                HallScreenView(state: .waiting(title: "Квиз-конструктор", subtitle: "Выберите квиз на пульте"))
            }
        }
        .ignoresSafeArea()
        .background(QZColor.background)
    }
}

#if os(iOS)
/// Отдаёт внешнему дисплею отдельную сцену с экраном зала; основная сцена остаётся за SwiftUI.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive {
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
        }
        return configuration
    }
}

@MainActor
final class ExternalDisplaySceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        let host = UIHostingController(rootView: HallRootView())
        host.view.backgroundColor = UIColor(QZColor.background)
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        HallDisplayHub.shared.isExternalDisplayConnected = true
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        HallDisplayHub.shared.isExternalDisplayConnected = false
        window = nil
    }
}
#endif
