#if canImport(UniformTypeIdentifiers)
import Foundation
import UniformTypeIdentifiers

/// Временные файлы для медиа из SwiftData: AVPlayer и HTTP-сервер игры работают с файлами, а не с Data.
public enum MediaFileCache {
    public static var directory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("QuizMedia", isDirectory: true)
    }

    /// Расширение файла по UTI («mp4», «heic»…).
    public static func fileExtension(for uti: String) -> String {
        UTType(uti)?.preferredFilenameExtension ?? "bin"
    }

    /// Файл с данными медиа; создаётся при первом обращении.
    public static func url(id: UUID, data: Data, uti: String) throws -> URL {
        let url = directory.appendingPathComponent("\(id.uuidString).\(fileExtension(for: uti))")
        if !FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        }
        return url
    }

    /// Удалить файл (например, после замены медиа).
    public static func remove(id: UUID, uti: String) {
        let url = directory.appendingPathComponent("\(id.uuidString).\(fileExtension(for: uti))")
        try? FileManager.default.removeItem(at: url)
    }
}

#if canImport(SwiftData)
public extension MediaAsset {
    /// Файл с данными этого медиа во временной папке.
    func fileURL() throws -> URL {
        try MediaFileCache.url(id: id, data: data, uti: uti)
    }

    var clip: ClipRange? {
        get {
            guard let clipStart, let clipEnd else { return nil }
            return ClipRange(start: clipStart, end: clipEnd)
        }
        set {
            clipStart = newValue?.start
            clipEnd = newValue?.end
        }
    }
}
#endif
#endif
