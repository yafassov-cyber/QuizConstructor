#if canImport(AVFoundation) && canImport(Observation)
import Foundation
import AVFoundation
import Observation

/// Проигрывание фрагмента: с начала фрагмента до его конца, затем пауза.
/// Используется для предпрослушивания в конструкторе и на экране зала.
@MainActor
@Observable
public final class ClipPlayer {
    public let player = AVPlayer()
    public private(set) var isPlaying = false
    /// Сколько секунд фрагмента уже проиграно.
    public private(set) var elapsed: Double = 0
    /// Длина текущего фрагмента.
    public private(set) var clipLength: Double = 0

    @ObservationIgnored private var boundaryObserver: Any?
    @ObservationIgnored private var periodicObserver: Any?
    @ObservationIgnored private var currentURL: URL?
    @ObservationIgnored private var clipStart: Double = 0

    public init() {}

    /// Готовит файл (для видео — показывает кадр в точке `seconds`).
    public func load(_ url: URL, at seconds: Double = 0) {
        if currentURL != url {
            currentURL = url
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
        }
        seek(to: seconds)
    }

    public func play(_ url: URL, clip: ClipRange) {
        stop()
        load(url, at: clip.start)
        clipStart = clip.start
        clipLength = clip.length
        elapsed = 0

        let end = NSValue(time: CMTime(seconds: clip.end, preferredTimescale: 600))
        boundaryObserver = player.addBoundaryTimeObserver(forTimes: [end], queue: .main) { [weak self] in
            MainActor.assumeIsolated { self?.finishClip() }
        }
        periodicObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.elapsed = min(self.clipLength, max(0, time.seconds - self.clipStart))
            }
        }
        player.play()
        isPlaying = true
    }

    public func stop() {
        player.pause()
        isPlaying = false
        removeObservers()
    }

    /// Сбросить плеер (новый вопрос).
    public func reset() {
        stop()
        player.replaceCurrentItem(with: nil)
        currentURL = nil
        elapsed = 0
        clipLength = 0
    }

    public func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func finishClip() {
        elapsed = clipLength
        stop()
    }

    private func removeObservers() {
        if let boundaryObserver { player.removeTimeObserver(boundaryObserver) }
        if let periodicObserver { player.removeTimeObserver(periodicObserver) }
        boundaryObserver = nil
        periodicObserver = nil
    }
}
#endif
