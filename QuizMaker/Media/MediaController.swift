import Foundation
import SwiftData
import UniformTypeIdentifiers
import Observation
import QuizKit

/// Общая точка для прикрепления медиа на экране утверждения:
/// один `fileImporter` на экран (несколько в одной иерархии конфликтуют), индикаторы загрузки и ошибки.
@MainActor
@Observable
final class MediaController {
    struct FileTarget {
        let question: Question
        let slot: Int
        let kind: MediaKind
    }

    var context: ModelContext?
    var fileTarget: FileTarget?
    var errorMessage: String?
    private(set) var busyKeys: Set<String> = []

    var allowedTypes: [UTType] { MediaAttacher.allowedTypes(for: fileTarget?.kind ?? .image) }

    func isBusy(_ question: Question, slot: Int) -> Bool {
        busyKeys.contains(Self.key(question, slot))
    }

    func requestFile(for question: Question, slot: Int, kind: MediaKind) {
        fileTarget = FileTarget(question: question, slot: slot, kind: kind)
    }

    func handleFile(_ result: Result<URL, any Error>) {
        guard let target = fileTarget else { return }
        fileTarget = nil
        switch result {
        case .success(let url):
            if target.kind == .image {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    attachImage(try Data(contentsOf: url), to: target.question, slot: target.slot)
                } catch {
                    errorMessage = MediaAttacher.describe(error)
                }
            } else {
                attachTimed(from: url, kind: target.kind, to: target.question, securityScoped: true)
            }
        case .failure(let error):
            errorMessage = MediaAttacher.describe(error)
        }
    }

    func attachImage(_ data: Data, to question: Question, slot: Int) {
        guard let context else { return }
        run(Self.key(question, slot)) {
            try await MediaAttacher.attachImage(data, to: question, slot: slot, context: context)
        }
    }

    /// `temporaryCopy` — файл создан нами (из медиатеки) и удаляется после прикрепления.
    func attachTimed(from url: URL, kind: MediaKind, to question: Question,
                     securityScoped: Bool, temporaryCopy: Bool = false) {
        guard let context else { return }
        run(Self.key(question, 0)) {
            defer { if temporaryCopy { try? FileManager.default.removeItem(at: url) } }
            try await MediaAttacher.attachTimedMedia(from: url, kind: kind, to: question,
                                                     context: context, securityScoped: securityScoped)
        }
    }

    func remove(_ asset: MediaAsset, from question: Question) {
        guard let context else { return }
        MediaAttacher.remove(asset, from: question, context: context)
    }

    func report(_ error: any Error) {
        errorMessage = MediaAttacher.describe(error)
    }

    private func run(_ key: String, _ operation: @escaping @MainActor () async throws -> Void) {
        busyKeys.insert(key)
        Task {
            do {
                try await operation()
            } catch {
                errorMessage = MediaAttacher.describe(error)
            }
            busyKeys.remove(key)
        }
    }

    private static func key(_ question: Question, _ slot: Int) -> String {
        "\(question.id.uuidString)-\(slot)"
    }
}
