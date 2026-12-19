import Foundation

/// Минимальный HTTP/1.1 для игрового сервера: разбор запроса и сборка ответа.
public struct HTTPRequest: Sendable, Equatable {
    public var method: String
    /// Путь без строки запроса: «/play».
    public var path: String
    public var query: [String: String]
    /// Заголовки с ключами в нижнем регистре.
    public var headers: [String: String]

    public func header(_ name: String) -> String? { headers[name.lowercased()] }

    public var isWebSocketUpgrade: Bool {
        header("upgrade")?.lowercased() == "websocket"
            && (header("connection")?.lowercased().contains("upgrade") ?? false)
            && header("sec-websocket-key") != nil
    }

    /// Разбирает заголовок запроса, если он пришёл целиком.
    /// - Returns: запрос и количество байт заголовка, либо `nil`, если данных пока мало.
    public static func parse(_ data: [UInt8]) -> (request: HTTPRequest, length: Int)? {
        guard let end = headerEnd(in: data) else { return nil }
        guard let text = String(bytes: data[0..<end], encoding: .utf8) else { return nil }
        var lines = text.components(separatedBy: "\r\n")
        guard !lines.isEmpty else { return nil }
        let requestLine = lines.removeFirst().split(separator: " ", omittingEmptySubsequences: true)
        guard requestLine.count >= 2 else { return nil }

        var headers: [String: String] = [:]
        for line in lines where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        let target = String(requestLine[1])
        let parts = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = String(parts[0]).removingPercentEncoding ?? String(parts[0])
        var query: [String: String] = [:]
        if parts.count > 1 {
            for pair in parts[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = String(kv[0]).removingPercentEncoding ?? String(kv[0])
                let value = kv.count > 1 ? (String(kv[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? "") : ""
                query[key] = value
            }
        }
        return (HTTPRequest(method: String(requestLine[0]).uppercased(), path: path, query: query, headers: headers), end + 4)
    }

    private static func headerEnd(in data: [UInt8]) -> Int? {
        guard data.count >= 4 else { return nil }
        for i in 0...(data.count - 4) where data[i] == 13 && data[i + 1] == 10 && data[i + 2] == 13 && data[i + 3] == 10 {
            return i
        }
        return nil
    }
}

public struct HTTPResponse: Sendable {
    public var status: Int
    public var reason: String
    public var headers: [(String, String)]
    public var body: Data

    public init(status: Int, reason: String, headers: [(String, String)] = [], body: Data = Data()) {
        self.status = status
        self.reason = reason
        self.headers = headers
        self.body = body
    }

    /// Заголовок ответа (без тела). `Content-Length` добавляется, если не указан.
    public func headData(contentLength: Int? = nil) -> Data {
        var lines = ["HTTP/1.1 \(status) \(reason)"]
        var hasLength = false
        for (name, value) in headers {
            if name.lowercased() == "content-length" { hasLength = true }
            lines.append("\(name): \(value)")
        }
        if !hasLength { lines.append("Content-Length: \(contentLength ?? body.count)") }
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }

    public var data: Data { headData() + body }

    public static func text(_ status: Int, _ reason: String, _ text: String) -> HTTPResponse {
        HTTPResponse(status: status, reason: reason,
                     headers: [("Content-Type", "text/plain; charset=utf-8"), ("Connection", "close")],
                     body: Data(text.utf8))
    }

    public static func file(_ data: Data, mime: String, cache: Bool = true) -> HTTPResponse {
        HTTPResponse(status: 200, reason: "OK",
                     headers: [("Content-Type", mime),
                               ("Cache-Control", cache ? "max-age=3600" : "no-store"),
                               ("Connection", "keep-alive")],
                     body: data)
    }
}

/// Диапазон байт из заголовка `Range` (для перемотки аудио и видео).
public struct ByteRange: Sendable, Equatable {
    public var start: Int
    /// Включительно.
    public var end: Int

    public var length: Int { end - start + 1 }

    /// `bytes=0-499`, `bytes=500-`, `bytes=-500`. Несколько диапазонов не поддерживаются — берётся первый.
    /// - Returns: `nil`, если заголовка нет или он не подходит (тогда отдаётся весь файл);
    ///   `.failure`, если диапазон за пределами файла (416).
    public static func parse(_ header: String?, fileSize: Int) -> Result<ByteRange, RangeError>? {
        guard let header, header.lowercased().hasPrefix("bytes=") else { return nil }
        let spec = header.dropFirst(6).split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, fileSize > 0 else { return nil }
        if parts[0].isEmpty {
            guard let suffix = Int(parts[1]), suffix > 0 else { return nil }
            return .success(ByteRange(start: max(0, fileSize - suffix), end: fileSize - 1))
        }
        guard let start = Int(parts[0]) else { return nil }
        guard start < fileSize else { return .failure(RangeError()) }
        let end = parts[1].isEmpty ? fileSize - 1 : min(Int(parts[1]) ?? (fileSize - 1), fileSize - 1)
        guard end >= start else { return .failure(RangeError()) }
        return .success(ByteRange(start: start, end: end))
    }

    public struct RangeError: Error, Equatable {}
}

/// MIME-типы для ресурсов и медиа.
public enum MIME {
    public static func forExtension(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html": "text/html; charset=utf-8"
        case "css": "text/css; charset=utf-8"
        case "js": "text/javascript; charset=utf-8"
        case "json": "application/json; charset=utf-8"
        case "ttf": "font/ttf"
        case "svg": "image/svg+xml"
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "heic": "image/heic"
        case "mp3": "audio/mpeg"
        case "m4a": "audio/mp4"
        case "wav": "audio/wav"
        case "mp4": "video/mp4"
        case "mov": "video/quicktime"
        default: "application/octet-stream"
        }
    }
}
