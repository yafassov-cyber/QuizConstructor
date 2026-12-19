import Foundation

public enum MediaError: Error, Equatable, Sendable {
    case unreadableImage
    case unreadableMedia
    case videoWithoutAudio
    case noVideoTrack
    case noAudioTrack
    case tooShort

    public var message: String {
        switch self {
        case .unreadableImage: "Не удалось прочитать картинку. Попробуйте другой файл (JPEG, PNG или HEIC)."
        case .unreadableMedia: "Не удалось открыть файл. Попробуйте другой формат."
        case .videoWithoutAudio: "В видео нет звука — такое видео не подходит. Выберите ролик со звуком."
        case .noVideoTrack: "В файле нет видео. Выберите файл MP4 или MOV."
        case .noAudioTrack: "В файле нет звука. Выберите файл MP3, M4A или WAV."
        case .tooShort: "Файл слишком короткий: нужна хотя бы 1 секунда."
        }
    }
}
