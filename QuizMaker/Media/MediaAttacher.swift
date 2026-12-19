import Foundation
import SwiftData
import UniformTypeIdentifiers
import QuizKit

/// Прикрепление, замена и удаление медиа у вопроса.
@MainActor
enum MediaAttacher {
    static let imageTypes: [UTType] = [.image]
    static let audioTypes: [UTType] = [.mp3, .mpeg4Audio, .wav]
    static let videoTypes: [UTType] = [.mpeg4Movie, .quickTimeMovie]

    static func allowedTypes(for kind: MediaKind) -> [UTType] {
        switch kind {
        case .image: imageTypes
        case .audio: audioTypes
        case .video: videoTypes
        }
    }

    /// Картинка: сжимается до 1920 px по длинной стороне (в фоне) и кладётся в слот.
    static func attachImage(_ data: Data, to question: Question, slot: Int, context: ModelContext) async throws {
        let prepared = try await Task.detached(priority: .userInitiated) {
            try ImageProcessor.prepare(data)
        }.value
        let asset = MediaAsset(kind: .image, slot: slot, data: prepared.data, uti: prepared.uti)
        put(asset, into: question, context: context)
    }

    /// Аудио или видео из файла: проверка дорожек, чтение данных, фрагмент по умолчанию.
    static func attachTimedMedia(from url: URL, kind: MediaKind, to question: Question,
                                 context: ModelContext, securityScoped: Bool) async throws {
        let accessing = securityScoped && url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let info = try await MediaInspector.inspect(url)
        try MediaInspector.validate(info, for: kind)
        let data = try await Task.detached(priority: .userInitiated) {
            try Data(contentsOf: url, options: .mappedIfSafe)
        }.value

        let fallback: UTType = kind == .audio ? .audio : .movie
        let uti = (UTType(filenameExtension: url.pathExtension) ?? fallback).identifier
        let asset = MediaAsset(kind: kind, slot: 0, data: data, uti: uti)
        asset.clip = ClipRange.defaultRange(for: kind, duration: info.duration)
        put(asset, into: question, context: context)
    }

    /// Кладёт медиа в слот, заменяя прежнее.
    static func put(_ asset: MediaAsset, into question: Question, context: ModelContext) {
        if let old = question.media(inSlot: asset.slot) {
            remove(old, from: question, context: context)
        }
        question.media.append(asset)
        try? context.save()
    }

    static func remove(_ asset: MediaAsset, from question: Question, context: ModelContext) {
        MediaFileCache.remove(id: asset.id, uti: asset.uti)
        question.media.removeAll { $0.id == asset.id }
        context.delete(asset)
        try? context.save()
    }

    /// После смены типа вопроса убирает медиа, которые ему больше не подходят.
    static func removeIncompatibleMedia(of question: Question, context: ModelContext) {
        let incompatible = question.media.filter {
            $0.kind != question.type.mediaKind || $0.slot >= question.type.mediaSlots
        }
        for asset in incompatible { remove(asset, from: question, context: context) }
    }

    static func removeAllMedia(of question: Question, context: ModelContext) {
        for asset in question.media { remove(asset, from: question, context: context) }
    }

    /// Текст ошибки для автора.
    static func describe(_ error: any Error) -> String {
        if let error = error as? MediaError { return error.message }
        return "Не удалось прикрепить файл: \(error.localizedDescription)"
    }
}

// MARK: - Transferable

/// Картинка из перетаскивания или буфера обмена.
struct ImagePayload: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { ImagePayload(data: $0) }
    }
}

/// Видео из медиатеки (PhotosPicker): копия файла во временной папке.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Picked", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let copy = directory.appendingPathComponent("\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}
