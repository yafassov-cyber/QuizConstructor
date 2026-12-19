#if canImport(Network)
import Foundation
import Network

/// Игровой сервер в локальной сети: страницы игрока и зала, медиа (с `Range`) и WebSocket — на одном порту.
/// Публикует Bonjour-сервис `_quizhall._tcp` для приложения `QuizHall`.
///
/// Всё состояние живёт на собственной очереди; события отдаются на главный актор.
public final class GameServer: @unchecked Sendable {
    public struct ClientID: Hashable, Sendable {
        let raw = UUID()
    }

    public enum Event: Sendable {
        case connected(ClientID)
        case message(ClientID, ClientMessage)
        case disconnected(ClientID)
    }

    public static let serviceType = "_quizhall._tcp"
    public static let roomHeader = "x-quiz-room"

    public let roomCode: String
    private let serviceName: String
    private let mediaFiles: [String: URL]
    private let onEvent: @MainActor @Sendable (Event) -> Void
    private let queue = DispatchQueue(label: "quizkit.gameserver")
    private var listener: NWListener?
    private var clients: [ClientID: ClientConnection] = [:]
    private var resources: [String: (Data, String)] = [:]

    /// - Parameters:
    ///   - media: файлы медиа по id (`uuidString`).
    ///   - onEvent: вызывается на главном акторе.
    public init(roomCode: String, serviceName: String, media: [UUID: URL],
                onEvent: @escaping @MainActor @Sendable (Event) -> Void) {
        self.roomCode = roomCode
        self.serviceName = serviceName
        self.mediaFiles = Dictionary(uniqueKeysWithValues: media.map { ($0.key.uuidString.lowercased(), $0.value) })
        self.onEvent = onEvent
        self.resources = Self.loadResources()
    }

    /// Случайный 4-значный код комнаты.
    public static func makeRoomCode() -> String {
        String(Int.random(in: 1000...9999))
    }

    /// Запускает сервер: сначала на `preferredPort`, если занят — на любом свободном.
    /// - Returns: порт.
    public func start(preferredPort: UInt16 = 8080) async throws -> UInt16 {
        do {
            return try await listen(on: NWEndpoint.Port(rawValue: preferredPort) ?? .any)
        } catch {
            return try await listen(on: .any)
        }
    }

    public func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            for client in self.clients.values { client.close() }
            self.clients.removeAll()
        }
    }

    public func send(_ text: String, to id: ClientID) {
        queue.async { self.clients[id]?.sendText(text) }
    }

    public func disconnect(_ id: ClientID) {
        queue.async { self.clients[id]?.close() }
    }

    // MARK: - Listener

    private func listen(on port: NWEndpoint.Port) async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.includePeerToPeer = false
        let listener = try NWListener(using: parameters, on: port)
        listener.service = NWListener.Service(name: serviceName, type: Self.serviceType, domain: nil,
                                              txtRecord: NWTXTRecord(["room": roomCode]))
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, any Error>) in
            let resumed = ResumeOnce()
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                switch state {
                case .ready:
                    if resumed.claim() { continuation.resume(returning: listener?.port?.rawValue ?? 0) }
                case .failed(let error):
                    listener?.cancel()
                    if resumed.claim() { continuation.resume(throwing: error) }
                case .cancelled:
                    if resumed.claim() { continuation.resume(throwing: CancellationError()) }
                default:
                    break
                }
                _ = self
            }
            queue.async {
                self.listener = listener
                listener.start(queue: self.queue)
            }
        }
    }

    private func accept(_ connection: NWConnection) {
        let id = ClientID()
        let client = ClientConnection(id: id, connection: connection, server: self)
        clients[id] = client
        client.start(queue: queue)
    }

    // MARK: - Вызовы от соединений (на очереди сервера)

    fileprivate func clientUpgraded(_ id: ClientID) {
        emit(.connected(id))
    }

    fileprivate func clientSent(_ id: ClientID, text: String) {
        guard let message = try? ClientMessage.decode(text) else { return }
        emit(.message(id, message))
    }

    fileprivate func clientClosed(_ id: ClientID, wasWebSocket: Bool) {
        clients[id] = nil
        if wasWebSocket { emit(.disconnected(id)) }
    }

    fileprivate func isValidRoom(_ request: HTTPRequest) -> Bool {
        (request.query["room"] ?? request.header(Self.roomHeader)) == roomCode
    }

    private func emit(_ event: Event) {
        let handler = onEvent
        Task { @MainActor in handler(event) }
    }

    // MARK: - Маршруты

    fileprivate enum Route {
        case data(HTTPResponse)
        case file(URL, mime: String)
    }

    fileprivate func route(_ request: HTTPRequest) -> Route {
        guard request.method == "GET" || request.method == "HEAD" else {
            return .data(.text(405, "Method Not Allowed", "Метод не поддерживается"))
        }
        let path = request.path
        switch path {
        case "/", "/index.html":
            let query = request.query["room"].map { "?room=\($0)" } ?? ""
            return .data(HTTPResponse(status: 302, reason: "Found", headers: [("Location", "/play\(query)")]))
        case "/play":
            return resource("player.html")
        case "/hall":
            return resource("hall.html")
        default:
            break
        }
        if path.hasPrefix("/static/") {
            return resource(String(path.dropFirst("/static/".count)))
        }
        if path.hasPrefix("/fonts/") {
            return resource("fonts/" + String(path.dropFirst("/fonts/".count)))
        }
        if path.hasPrefix("/media/") {
            let name = String(path.dropFirst("/media/".count))
            let id = String(name.split(separator: ".").first ?? "").lowercased()
            if let url = mediaFiles[id] {
                return .file(url, mime: MIME.forExtension(url.pathExtension))
            }
        }
        return .data(.text(404, "Not Found", "Не найдено"))
    }

    private func resource(_ name: String) -> Route {
        guard !name.contains(".."), let (data, mime) = resources[name] else {
            return .data(.text(404, "Not Found", "Не найдено"))
        }
        return .data(.file(data, mime: mime, cache: !name.hasSuffix(".html")))
    }

    /// Страницы и шрифты из ресурсов пакета.
    private static func loadResources() -> [String: (Data, String)] {
        var result: [String: (Data, String)] = [:]
        let bundle = Bundle.module
        for name in ["player.html", "hall.html", "app.css", "player.js", "hall.js"] {
            let parts = name.split(separator: ".")
            if let url = bundle.url(forResource: String(parts[0]), withExtension: String(parts[1]), subdirectory: "Web"),
               let data = try? Data(contentsOf: url) {
                result[name] = (data, MIME.forExtension(String(parts[1])))
            }
        }
        for font in QZFontFiles.all {
            if let url = bundle.url(forResource: font, withExtension: "ttf", subdirectory: "Fonts"),
               let data = try? Data(contentsOf: url) {
                result["fonts/\(font).ttf"] = (data, "font/ttf")
            }
        }
        return result
    }
}

/// Имена файлов шрифтов (общие для приложения и веб-страниц).
public enum QZFontFiles {
    public static let all = ["Unbounded-Medium", "Inter-Regular", "Inter-Medium", "JetBrainsMono-Regular", "JetBrainsMono-Medium"]
}

/// Однократное продолжение для continuation.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

// MARK: - Соединение

/// Одно TCP-соединение: сначала HTTP (страницы и медиа, keep-alive), затем, возможно, WebSocket.
private final class ClientConnection: @unchecked Sendable {
    let id: GameServer.ClientID
    private let connection: NWConnection
    private weak var server: GameServer?
    private var buffer: [UInt8] = []
    private var isWebSocket = false
    private var fragments: [UInt8] = []
    private var isClosed = false
    private var isSendingFile = false

    private static let chunkSize = 512 * 1024

    init(id: GameServer.ClientID, connection: NWConnection, server: GameServer) {
        self.id = id
        self.connection = connection
        self.server = server
    }

    func start(queue: DispatchQueue) {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.finish()
            default: break
            }
        }
        connection.start(queue: queue)
        receive()
    }

    func close() {
        connection.cancel()
    }

    func sendText(_ text: String) {
        guard isWebSocket, !isClosed else { return }
        connection.send(content: WebSocket.text(text), completion: .contentProcessed { _ in })
    }

    private func finish() {
        guard !isClosed else { return }
        isClosed = true
        server?.clientClosed(id, wasWebSocket: isWebSocket)
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buffer.append(contentsOf: data)
                self.process()
            }
            if isComplete || error != nil {
                self.close()
                return
            }
            if !self.isClosed { self.receive() }
        }
    }

    private func process() {
        if isWebSocket {
            processFrames()
        } else {
            processHTTP()
        }
    }

    // MARK: HTTP

    private func processHTTP() {
        // Запросы обрабатываются по одному: пока отдаётся файл, следующий ждёт в буфере.
        while !isWebSocket, !isSendingFile, let (request, length) = HTTPRequest.parse(buffer) {
            buffer.removeFirst(length)
            guard buffer.count < 1_000_000 else { close(); return }
            handle(request)
        }
        if buffer.count > 64 * 1024 && !isWebSocket && !isSendingFile { close() } // слишком большой заголовок
        if isWebSocket { processFrames() }
    }

    private func handle(_ request: HTTPRequest) {
        guard let server else { return }
        if request.isWebSocketUpgrade {
            guard request.path == "/ws" || request.path == "/", server.isValidRoom(request),
                  let handshake = WebSocket.handshakeResponse(for: request) else {
                send(.text(403, "Forbidden", "Неверный код комнаты"), thenClose: true)
                return
            }
            connection.send(content: handshake, completion: .contentProcessed { _ in })
            isWebSocket = true
            server.clientUpgraded(id)
            return
        }
        switch server.route(request) {
        case .data(let response):
            send(request.method == "HEAD" ? HTTPResponse(status: response.status, reason: response.reason,
                                                         headers: response.headers + [("Content-Length", "\(response.body.count)")])
                                          : response,
                 thenClose: response.status >= 400)
        case .file(let url, let mime):
            sendFile(url, mime: mime, request: request)
        }
    }

    private func send(_ response: HTTPResponse, thenClose: Bool) {
        connection.send(content: response.data, completion: .contentProcessed { [weak self] _ in
            if thenClose { self?.close() }
        })
    }

    /// Медиафайл целиком или диапазоном (`Range`), кусками — без загрузки всего файла в память.
    private func sendFile(_ url: URL, mime: String, request: HTTPRequest) {
        guard let handle = try? FileHandle(forReadingFrom: url),
              let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue else {
            send(.text(404, "Not Found", "Не найдено"), thenClose: true)
            return
        }
        var start = 0, end = size - 1
        var head = HTTPResponse(status: 200, reason: "OK",
                                headers: [("Content-Type", mime), ("Accept-Ranges", "bytes"), ("Cache-Control", "max-age=3600")])
        switch ByteRange.parse(request.header("range"), fileSize: size) {
        case .success(let range):
            start = range.start
            end = range.end
            head = HTTPResponse(status: 206, reason: "Partial Content",
                                headers: head.headers + [("Content-Range", "bytes \(start)-\(end)/\(size)")])
        case .failure:
            try? handle.close()
            send(HTTPResponse(status: 416, reason: "Range Not Satisfiable", headers: [("Content-Range", "bytes */\(size)")]),
                 thenClose: false)
            return
        case nil:
            break
        }
        let length = max(0, end - start + 1)
        connection.send(content: head.headData(contentLength: length), completion: .contentProcessed { _ in })
        guard request.method != "HEAD", length > 0 else { try? handle.close(); return }

        isSendingFile = true
        do { try handle.seek(toOffset: UInt64(start)) } catch { try? handle.close(); close(); return }
        sendChunk(handle, remaining: length)
    }

    private func sendChunk(_ handle: FileHandle, remaining: Int) {
        guard !isClosed else { try? handle.close(); return }
        let count = min(Self.chunkSize, remaining)
        guard let data = try? handle.read(upToCount: count), !data.isEmpty else {
            try? handle.close()
            close()
            return
        }
        let left = remaining - data.count
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            guard let self else { try? handle.close(); return }
            if error != nil { try? handle.close(); self.close(); return }
            if left > 0 {
                self.sendChunk(handle, remaining: left)
            } else {
                try? handle.close()
                self.isSendingFile = false
                self.processHTTP()
            }
        })
    }

    // MARK: WebSocket

    private func processFrames() {
        while true {
            let decoded: (frame: WebSocket.Frame, length: Int)?
            do {
                decoded = try WebSocket.decode(buffer)
            } catch {
                close()
                return
            }
            guard let (frame, length) = decoded else { return }
            buffer.removeFirst(length)
            switch frame.opcode {
            case .text, .binary, .continuation:
                fragments.append(contentsOf: frame.payload)
                if frame.fin {
                    if let text = String(bytes: fragments, encoding: .utf8) { server?.clientSent(id, text: text) }
                    fragments.removeAll()
                } else if fragments.count > WebSocket.maxPayload {
                    close()
                    return
                }
            case .ping:
                connection.send(content: WebSocket.encode(.init(opcode: .pong, payload: frame.payload)),
                                completion: .contentProcessed { _ in })
            case .pong:
                break
            case .close:
                connection.send(content: WebSocket.encode(.init(opcode: .close, payload: [])),
                                completion: .contentProcessed { [weak self] _ in self?.close() })
                return
            }
        }
    }
}

// MARK: - Адрес в локальной сети

public enum LocalNetwork {
    /// IPv4-адрес устройства в Wi-Fi/Ethernet (en0, en1…), например `192.168.1.10`.
    public static func ipv4Address() -> String? {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return nil }
        defer { freeifaddrs(pointer) }

        var candidates: [(name: String, address: String)] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = entry.pointee
            guard let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(interface.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let address = String(cString: host)
            let name = String(cString: interface.ifa_name)
            candidates.append((name, address))
        }
        // Сначала Wi-Fi/Ethernet, затем точка доступа (bridge), затем остальное.
        let order = ["en0", "en1", "en2", "bridge100"]
        for name in order { if let match = candidates.first(where: { $0.name == name }) { return match.address } }
        return candidates.first(where: { !$0.address.hasPrefix("169.254") })?.address
    }
}
#endif
