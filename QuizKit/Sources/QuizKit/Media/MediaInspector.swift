#if canImport(AVFoundation)
import Foundation
import AVFoundation

/// Длительность и дорожки аудио/видео файла.
public enum MediaInspector {
    public struct Info: Sendable, Equatable {
        public let duration: Double
        public let hasAudio: Bool
        public let hasVideo: Bool
    }

    public static func inspect(_ url: URL) async throws(MediaError) -> Info {
        let asset = AVURLAsset(url: url)
        do {
            let duration = try await asset.load(.duration)
            let audio = try await asset.loadTracks(withMediaType: .audio)
            let video = try await asset.loadTracks(withMediaType: .video)
            let seconds = duration.seconds
            guard seconds.isFinite else { throw MediaError.unreadableMedia }
            return Info(duration: seconds, hasAudio: !audio.isEmpty, hasVideo: !video.isEmpty)
        } catch let error as MediaError {
            throw error
        } catch {
            throw .unreadableMedia
        }
    }

    /// Проверка файла для слота: аудио должно содержать звук; видео — картинку и обязательно звук.
    public static func validate(_ info: Info, for kind: MediaKind) throws(MediaError) {
        switch kind {
        case .image:
            return
        case .audio:
            guard info.hasAudio else { throw .noAudioTrack }
        case .video:
            guard info.hasVideo else { throw .noVideoTrack }
            guard info.hasAudio else { throw .videoWithoutAudio }
        }
        guard info.duration >= ClipRange.minimumLength else { throw .tooShort }
    }
}
#endif
