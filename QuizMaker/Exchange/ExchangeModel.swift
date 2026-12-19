import Foundation
import Observation
import QuizKit

/// Обмен с Claude и одновременно мост `ClipboardExchange` для генератора:
/// генератор отдаёт сюда запрос и ждёт, пока автор вставит ответ.
@MainActor
@Observable
final class ExchangeModel: ClipboardExchange {
    /// Что просим у Claude.
    enum Job: Sendable {
        /// Весь набор вопросов с запасом.
        case full(QuizRequest)
        /// Один вопрос взамен указанного (кнопка «Заменить»).
        case replacement(QuestionDraft, QuizRequest, existingPrompts: [String])

        var initialPrompt: String {
            switch self {
            case .full(let request):
                PromptBuilder.build(request)
            case .replacement(let question, let request, let existing):
                PromptBuilder.buildReplacement(for: question, request: request, existingPrompts: existing)
            }
        }
    }

    enum Phase: Equatable {
        case waiting
        case failed(String)
        case imported(ImportReport)
        case replaced(QuestionDraft)
    }

    let job: Job
    private(set) var prompt: String
    private(set) var phase: Phase = .waiting
    private(set) var didCopy = false
    var responseText = ""

    private var generatorTask: Task<Void, Never>?
    private var continuation: CheckedContinuation<String, any Error>?
    /// Ответ, отправленный, пока генератор ещё не попросил его.
    private var pendingResponse: String?

    init(job: Job) {
        self.job = job
        // Запрос нужен сразу, чтобы кнопка «Скопировать» работала мгновенно.
        self.prompt = job.initialPrompt
    }

    // MARK: - ClipboardExchange

    func exchange(prompt: String, expectedCount: Int) async throws -> String {
        self.prompt = prompt
        if let pendingResponse {
            self.pendingResponse = nil
            return pendingResponse
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
            }
        } onCancel: {
            Task { @MainActor in self.cancelPending() }
        }
    }

    // MARK: - Действия экрана

    func start() {
        guard generatorTask == nil else { return }
        generatorTask = Task { [job] in
            let generator: any QuestionGenerator = ClipboardClaudeGenerator(bridge: self)
            do {
                switch job {
                case .full(let request):
                    phase = .imported(try await generator.generate(request))
                case .replacement(let question, let request, let existing):
                    phase = .replaced(try await generator.generateReplacement(
                        for: question, request: request, existingPrompts: existing))
                }
            } catch is CancellationError {
                return
            } catch let error as ImportError {
                phase = .failed(error.message)
            } catch let error as GeneratorError {
                phase = .failed(error.message)
            } catch {
                phase = .failed("Не удалось разобрать ответ: \(error.localizedDescription)")
            }
            generatorTask = nil
        }
    }

    func copyPrompt() {
        Pasteboard.copy(prompt)
        didCopy = true
    }

    /// Ответ из буфера (через PasteButton).
    func paste(_ text: String) {
        responseText = text
        submit()
    }

    /// Ответ из файла .json.
    func importFile(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            paste(try String(contentsOf: url, encoding: .utf8))
        } catch {
            phase = .failed("Не удалось прочитать файл: \(error.localizedDescription)")
        }
    }

    /// Отправляет текст из поля на разбор.
    func submit() {
        let text = responseText
        if let continuation {
            self.continuation = nil
            continuation.resume(returning: text)
        } else {
            // Предыдущая попытка уже завершилась (ошибкой или успехом) — запускаем новую.
            pendingResponse = text
            start()
        }
    }

    func stop() {
        generatorTask?.cancel()
        generatorTask = nil
        cancelPending()
    }

    private func cancelPending() {
        continuation?.resume(throwing: CancellationError())
        continuation = nil
    }

    var isFinished: Bool {
        switch phase {
        case .imported, .replaced: true
        case .waiting, .failed: false
        }
    }
}
