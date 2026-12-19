#if canImport(SwiftUI) && canImport(AVFoundation)
import SwiftUI
import AVFoundation

/// Откуда экран зала берёт медиа. На устройстве ведущего — из SwiftData, на Apple TV — из загруженных файлов.
public struct HallMediaContext {
    /// Картинка по id медиафайла.
    public var image: @MainActor (UUID) -> CGImage?
    /// Плеер для видео и аудио (общий: звук идёт с одного устройства).
    public var player: AVPlayer?
    /// Идёт ли фрагмент, сколько проиграно и сколько всего.
    public var isPlaying: Bool
    public var elapsed: Double
    public var clipLength: Double

    public init(image: @escaping @MainActor (UUID) -> CGImage? = { _ in nil },
                player: AVPlayer? = nil, isPlaying: Bool = false, elapsed: Double = 0, clipLength: Double = 0) {
        self.image = image
        self.player = player
        self.isPlaying = isPlaying
        self.elapsed = elapsed
        self.clipLength = clipLength
    }

    public var playbackProgress: Double {
        clipLength > 0 ? min(1, elapsed / clipLength) : 0
    }
}

/// Слой видео без системных элементов управления (на экране зала ими управляет ведущий).
public struct PlayerSurface: View {
    let player: AVPlayer

    public init(player: AVPlayer) { self.player = player }

    public var body: some View {
        PlayerLayerRepresentable(player: player)
    }
}

#if canImport(UIKit)
import UIKit

private struct PlayerLayerRepresentable: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PlayerUIView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }

    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
#elseif canImport(AppKit)
import AppKit

private struct PlayerLayerRepresentable: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerNSView {
        let view = PlayerNSView()
        view.playerLayer.player = player
        return view
    }

    func updateNSView(_ view: PlayerNSView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }

    final class PlayerNSView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer = CALayer()
            layer?.backgroundColor = NSColor.black.cgColor
            playerLayer.videoGravity = .resizeAspect
            layer?.addSublayer(playerLayer)
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            playerLayer.frame = bounds
        }
    }
}
#endif
#endif
