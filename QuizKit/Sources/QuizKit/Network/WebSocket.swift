import Foundation

/// WebSocket (RFC 6455) поверх обычного TCP: рукопожатие и кадры.
/// Свой разбор нужен, чтобы страницы, медиа и WebSocket работали на одном порту.
public enum WebSocket {
    static let magic = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

    /// Значение `Sec-WebSocket-Accept` для ключа клиента.
    public static func acceptKey(for clientKey: String) -> String {
        Data(SHA1.hash(Array((clientKey.trimmingCharacters(in: .whitespaces) + magic).utf8))).base64EncodedString()
    }

    public static func handshakeResponse(for request: HTTPRequest) -> Data? {
        guard let key = request.header("sec-websocket-key") else { return nil }
        let text = [
            "HTTP/1.1 101 Switching Protocols",
            "Upgrade: websocket",
            "Connection: Upgrade",
            "Sec-WebSocket-Accept: \(acceptKey(for: key))",
        ].joined(separator: "\r\n") + "\r\n\r\n"
        return Data(text.utf8)
    }

    public enum Opcode: UInt8, Sendable {
        case continuation = 0x0, text = 0x1, binary = 0x2, close = 0x8, ping = 0x9, pong = 0xA
    }

    public struct Frame: Sendable, Equatable {
        public var fin: Bool
        public var opcode: Opcode
        public var payload: [UInt8]

        public init(fin: Bool = true, opcode: Opcode, payload: [UInt8]) {
            self.fin = fin
            self.opcode = opcode
            self.payload = payload
        }

        public var text: String? { String(bytes: payload, encoding: .utf8) }
    }

    /// Кадр от сервера (без маски).
    public static func encode(_ frame: Frame) -> Data {
        var out: [UInt8] = [(frame.fin ? 0x80 : 0) | frame.opcode.rawValue]
        let count = frame.payload.count
        if count < 126 {
            out.append(UInt8(count))
        } else if count <= 0xFFFF {
            out.append(126)
            out.append(UInt8(count >> 8)); out.append(UInt8(count & 0xFF))
        } else {
            out.append(127)
            for shift in stride(from: 56, through: 0, by: -8) { out.append(UInt8((UInt64(count) >> UInt64(shift)) & 0xFF)) }
        }
        out.append(contentsOf: frame.payload)
        return Data(out)
    }

    public static func text(_ string: String) -> Data { encode(Frame(opcode: .text, payload: Array(string.utf8))) }

    /// Кадр от клиента (с маской, как требует стандарт; немаскированные тоже принимаем).
    /// Для тестов и для клиента.
    public static func encodeMasked(_ frame: Frame, mask: [UInt8] = [0x12, 0x34, 0x56, 0x78]) -> [UInt8] {
        var out = Array(encode(Frame(fin: frame.fin, opcode: frame.opcode, payload: [])))
        let count = frame.payload.count
        out.removeLast(out.count - 1)
        if count < 126 {
            out.append(0x80 | UInt8(count))
        } else if count <= 0xFFFF {
            out.append(0x80 | 126); out.append(UInt8(count >> 8)); out.append(UInt8(count & 0xFF))
        } else {
            out.append(0x80 | 127)
            for shift in stride(from: 56, through: 0, by: -8) { out.append(UInt8((UInt64(count) >> UInt64(shift)) & 0xFF)) }
        }
        out.append(contentsOf: mask)
        for (i, byte) in frame.payload.enumerated() { out.append(byte ^ mask[i % 4]) }
        return out
    }

    public enum DecodeError: Error, Equatable { case tooLarge, protocolError }

    /// Максимальный размер сообщения от клиента (ответы игроков маленькие).
    public static let maxPayload = 64 * 1024

    /// Достаёт один кадр из начала буфера.
    /// - Returns: кадр и сколько байт он занял, или `nil`, если данных пока мало.
    public static func decode(_ buffer: [UInt8]) throws(DecodeError) -> (frame: Frame, length: Int)? {
        guard buffer.count >= 2 else { return nil }
        let fin = buffer[0] & 0x80 != 0
        guard let opcode = Opcode(rawValue: buffer[0] & 0x0F) else { throw .protocolError }
        let masked = buffer[1] & 0x80 != 0
        var length = Int(buffer[1] & 0x7F)
        var offset = 2
        if length == 126 {
            guard buffer.count >= 4 else { return nil }
            length = Int(buffer[2]) << 8 | Int(buffer[3])
            offset = 4
        } else if length == 127 {
            guard buffer.count >= 10 else { return nil }
            var value: UInt64 = 0
            for i in 2..<10 { value = value << 8 | UInt64(buffer[i]) }
            guard value <= UInt64(maxPayload) else { throw .tooLarge }
            length = Int(value)
            offset = 10
        }
        guard length <= maxPayload else { throw .tooLarge }
        var mask: [UInt8] = []
        if masked {
            guard buffer.count >= offset + 4 else { return nil }
            mask = Array(buffer[offset..<offset + 4])
            offset += 4
        }
        guard buffer.count >= offset + length else { return nil }
        var payload = Array(buffer[offset..<offset + length])
        if masked { for i in payload.indices { payload[i] ^= mask[i % 4] } }
        return (Frame(fin: fin, opcode: opcode, payload: payload), offset + length)
    }
}
