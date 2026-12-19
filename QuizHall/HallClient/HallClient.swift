import Foundation
import Network
import Observation
import ImageIO
import QuizKit

/// Подключение экрана зала к ведущему: WebSocket поверх `NWConnection`, предзагрузка медиа
/// и локальное проигрывание фрагментов по команде ведущего.
@MainActor
@Observable
final class HallClient {
    enum Status: Equatable {
        case connecting
        case connected
        case reconnecting
        case failed(String)
    }

    let host: HallBrowser.Host
    let player = ClipPlayer()
    private(set) var status: Status = .connecting
    private(set) var state: HallState
    private(set) var images: [UUID: CGImage] = [:]
    private(set) var loaded = 0
    private(set) var total = 0

    @ObservationIgnored private var connection: NWConnection?
    @ObservationIgnored private var baseURL: URL?
    @ObservationIgnored private var assets: [UUID: ServerMessage.PreloadItem] = [:]
    @ObservationIgnored private var files: [UUID: URL] = [:]
    @ObservationIgnored private var mediaCommand: Int?
    @ObservationIgnored private var preparedQuestion: UUID?
    @ObservationIgnored private var downloadTask: Task<Void, Never>?
    @ObservationIgnored private var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var closed = false

    init(host: HallBrowser.Host) {
        self.host = host
        self.state = .waiting(title: host.name, subtitle: String(localized: "Подключаемся к ведущему…"))
    }

    // MARK: - Соединение

    func connect() {
        closed = false
        connection?.cancel()
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        webSocket.maximumMessageSize = 1 << 20
        // Путь у Bonjour-адреса — «/», поэтому код комнаты передаётся заголовком.
        webSocket.setAdditionalHeaders([(GameServer.roomHeader, host.room ?? "")])
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)

        let connection = NWConnection(to: host.endpoint, using: parameters)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                guard let self, let connection, connection === self.connection else { return }
                switch state {
                case .ready:
                    self.status = .connected
                    self.send(#"{"t":"join","role":"hall"}"#)
                    self.receive(on: connection)
                case .failed, .waiting:
                    self.scheduleReconnect()
                default:
                    break
                }
            }
        }
        self.connection = connection
        connection.start(queue: .main)
    }

    func disconnect() {
        closed = true
        reconnectTask?.cancel()
        downloadTask?.cancel()
        connection?.cancel()
        connection = nil
        player.reset()
    }

    private func scheduleReconnect() {
        guard !closed, reconnectTask == nil else { return }
        if status != .connecting { status = .reconnecting }
        connection?.cancel()
        connection = nil
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, !Task.isCancelled else { return }
            self.reconnectTask = nil
            self.connect()
        }
    }

    private func receive(on connection: NWConnection) {
        connection.receiveMessage { [weak self, weak connection] data, _, _, error in
            MainActor.assumeIsolated {
                guard let self, let connection, connection === self.connection else { return }
                if let data, let text = String(data: data, encoding: .utf8) {
                    self.handle(text)
                }
                if error == nil {
                    self.receive(on: connection)
                } else {
                    self.scheduleReconnect()
                }
            }
        }
    }

    private func send(_ text: String) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection?.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }

    // MARK: - Сообщения

    private func handle(_ text: String) {
        switch ServerMessage.decodeHall(text) {
        case .welcome(_, let base):
            baseURL = base.flatMap(URL.init(string:))
        case .preload(let items):
            startPreload(items)
        case .state(let newState, let command):
            state = newState
            prepareCurrentQuestion()
            if let previous = mediaCommand, command != previous { playClip() }
            mediaCommand = command
        case .error(let message):
            status = .failed(message)
            closed = true
            connection?.cancel()
        case nil:
            break
        }
    }

    // MARK: - Медиа

    private var currentQuestion: QuestionPresentation? {
        if case .question(let question) = state { question } else { nil }
    }

    /// Новый вопрос: остановить звук, подготовить видео на начале фрагмента, картинки этого и следующего вопроса.
    private func prepareCurrentQuestion() {
        guard let question = currentQuestion else {
            if preparedQuestion != nil { player.reset(); preparedQuestion = nil }
            return
        }
        guard question.questionID != preparedQuestion else { return }
        preparedQuestion = question.questionID
        player.reset()
        if let ref = question.media.first(where: { $0.slot == 0 }), ref.kind == .video, let url = url(for: ref.id) {
            player.load(url, at: ref.clipStart ?? 0)
        }
        decodeImages(for: question)
    }

    private func decodeImages(for question: QuestionPresentation) {
        var next: [UUID: CGImage] = [:]
        for ref in question.media where ref.kind == .image {
            if let cached = images[ref.id] {
                next[ref.id] = cached
            } else if let file = files[ref.id], let image = Self.decode(file) {
                next[ref.id] = image
            }
        }
        images = next
    }

    private func playClip() {
        guard let question = currentQuestion,
              let ref = question.media.first(where: { $0.slot == 0 }), ref.kind != .image,
              let url = url(for: ref.id) else { return }
        let clip = ref.clip ?? ClipRange.defaultRange(for: ref.kind, duration: .greatestFiniteMagnitude) ?? ClipRange(start: 0, end: 15)
        player.play(url, clip: clip)
    }

    /// Локальный файл, если уже загружен, иначе — прямо с сервера ведущего (он отдаёт Range-запросы).
    private func url(for id: UUID) -> URL? {
        if let file = files[id] { return file }
        guard let baseURL, let item = assets[id] else { return nil }
        return URL(string: item.path, relativeTo: baseURL)?.absoluteURL
    }

    private func startPreload(_ items: [ServerMessage.PreloadItem]) {
        downloadTask?.cancel()
        assets = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        total = items.count
        loaded = items.filter { files[$0.id] != nil }.count
        reportReady()
        guard let baseURL else { return }
        let pending = items.filter { files[$0.id] == nil }
        downloadTask = Task { [weak self] in
            let directory = URL.cachesDirectory.appending(path: "hall-media", directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // По одному файлу: сеть ведущего занята ещё и телефонами игроков.
            for item in pending {
                guard !Task.isCancelled, let source = URL(string: item.path, relativeTo: baseURL) else { return }
                let target = directory.appending(path: (item.path as NSString).lastPathComponent)
                do {
                    if !FileManager.default.fileExists(atPath: target.path) {
                        let (temporary, response) = try await URLSession.shared.download(from: source.absoluteURL)
                        guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
                        try? FileManager.default.removeItem(at: target)
                        try FileManager.default.moveItem(at: temporary, to: target)
                    }
                    self?.downloaded(item, at: target)
                } catch {
                    continue
                }
            }
        }
    }

    private func downloaded(_ item: ServerMessage.PreloadItem, at url: URL) {
        files[item.id] = url
        loaded = min(total, loaded + 1)
        reportReady()
        if let question = currentQuestion, question.media.contains(where: { $0.id == item.id && $0.kind == .image }) {
            decodeImages(for: question)
        }
    }

    private func reportReady() {
        send(#"{"t":"ready","loaded":\#(loaded),"total":\#(total)}"#)
    }

    private static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1920,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
