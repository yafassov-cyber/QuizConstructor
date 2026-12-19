import Foundation

/// Сообщение клиента серверу (раздел 9.3).
public enum ClientMessage: Sendable, Equatable {
    case join(name: String?, team: String?, role: Role, playerID: UUID?)
    case answer(index: Int, choice: Int?, text: String?)
    /// Экран зала загрузил медиа: сколько из скольких.
    case ready(loaded: Int, total: Int)

    public enum Role: String, Sendable, Codable { case player, hall }

    public enum DecodeError: Error, Equatable { case invalid }

    public static func decode(_ text: String) throws(DecodeError) -> ClientMessage {
        guard let data = text.data(using: .utf8),
              let raw = try? JSONDecoder().decode(Raw.self, from: data) else { throw .invalid }
        switch raw.t {
        case "join":
            return .join(name: raw.name, team: raw.team, role: Role(rawValue: raw.role ?? "player") ?? .player,
                         playerID: raw.playerId.flatMap(UUID.init(uuidString:)))
        case "answer":
            guard let index = raw.index else { throw .invalid }
            return .answer(index: index, choice: raw.choice, text: raw.text)
        case "ready":
            return .ready(loaded: raw.loaded ?? 0, total: raw.total ?? 0)
        default:
            throw .invalid
        }
    }

    private struct Raw: Decodable {
        var t: String
        var name: String?
        var team: String?
        var role: String?
        var playerId: String?
        var index: Int?
        var choice: Int?
        var text: String?
        var loaded: Int?
        var total: Int?
    }
}

/// Сообщение сервера клиентам. Каждое несёт экран целиком: новый клиент сразу видит текущее состояние.
public enum ServerMessage: Sendable, Equatable {
    case welcome(Welcome)
    case error(message: String)
    case lobby(Lobby)
    case question(PlayerQuestion)
    case locked(index: Int, answered: Bool)
    case reveal(PlayerReveal)
    case results(Results)
    case waiting(title: String, subtitle: String)
    /// Экран зала: состояние и счётчик команды «включить медиа».
    case hall(state: HallState, mediaCommand: Int)
    /// Экрану зала: какие медиа загрузить заранее.
    case preload(assets: [PreloadItem])

    public struct Welcome: Sendable, Equatable, Codable {
        public var role: ClientMessage.Role
        public var playerId: UUID?
        public var name: String?
        public var team: String?
        public var mode: GameMode
        public var title: String
        /// Адрес сервера, например `http://192.168.1.10:8080` — экрану зала для загрузки медиа.
        public var baseURL: String?
    }

    /// Медиафайл для предзагрузки: id и путь на сервере (с расширением — оно нужно AVPlayer).
    public struct PreloadItem: Sendable, Equatable, Codable {
        public var id: UUID
        public var kind: MediaKind
        public var path: String

        public init(id: UUID, kind: MediaKind, path: String) {
            self.id = id
            self.kind = kind
            self.path = path
        }
    }

    public struct LobbyPlayer: Sendable, Equatable, Codable {
        public var id: UUID
        public var name: String
        public var team: String?
        public var connected: Bool
    }

    public struct Lobby: Sendable, Equatable, Codable {
        public var title: String
        public var mode: GameMode
        public var players: [LobbyPlayer]
        /// Команды, которые уже есть (для выбора на странице входа).
        public var teams: [String]
    }

    public struct PlayerQuestion: Sendable, Equatable, Codable {
        public var index: Int
        public var total: Int
        public var type: String
        public var difficulty: Difficulty
        public var prompt: String
        public var options: [String]
        /// Время на телефоне может отличаться от времени ведущего — клиент считает от `remaining`.
        public var deadline: Double?
        public var remaining: Int?
        public var paused: Bool
        public var answered: Bool
        public var choice: Int?
        public var text: String?
        /// Можно ли отвечать с этого телефона (в «Кафе» отвечает только капитан — он и есть игрок).
        public var canAnswer: Bool
    }

    public struct Score: Sendable, Equatable, Codable {
        public var name: String
        public var score: Double
        public var isYou: Bool
    }

    public struct YourResult: Sendable, Equatable, Codable {
        public var answered: Bool
        public var correct: Bool
        public var points: Double
    }

    public struct PlayerReveal: Sendable, Equatable, Codable {
        public var index: Int
        public var total: Int
        public var prompt: String
        public var options: [String]
        public var correctIndex: Int?
        public var acceptedAnswer: String?
        public var fact: String?
        public var scores: [Score]
        public var you: YourResult?
    }

    public struct Results: Sendable, Equatable, Codable {
        public var title: String
        public var scores: [Score]
        public var final: Bool
    }

    /// JSON вида `{"t":"question", ...}`.
    public func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var object: [String: Any] = [:]
        func merge<T: Encodable>(_ value: T) {
            if let data = try? encoder.encode(value),
               let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                object.merge(dict) { _, new in new }
            }
        }
        switch self {
        case .welcome(let v): object["t"] = "welcome"; merge(v)
            if v.baseURL == nil { object["baseURL"] = nil }
        case .error(let message): object = ["t": "error", "message": message]
        case .lobby(let v): object["t"] = "lobby"; merge(v)
        case .question(let v): object["t"] = "question"; merge(v)
        case .locked(let index, let answered): object = ["t": "locked", "index": index, "answered": answered]
        case .reveal(let v): object["t"] = "reveal"; merge(v)
        case .results(let v): object["t"] = "results"; merge(v)
        case .waiting(let title, let subtitle): object = ["t": "waiting", "title": title, "subtitle": subtitle]
        case .hall(let state, let command):
            object = ["t": "hall", "mediaCommand": command]
            if let data = try? encoder.encode(state), let dict = try? JSONSerialization.jsonObject(with: data) {
                object["state"] = dict
            }
        case .preload(let assets):
            object["t"] = "preload"
            if let data = try? encoder.encode(assets), let array = try? JSONSerialization.jsonObject(with: data) {
                object["assets"] = array
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return #"{"t":"error","message":"encoding"}"# }
        return text
    }

    /// Разбор на стороне клиента (экран зала на Apple TV).
    public static func decodeHall(_ text: String) -> HallUpdate? {
        guard let data = text.data(using: .utf8),
              let head = try? JSONDecoder().decode(Head.self, from: data) else { return nil }
        switch head.t {
        case "hall":
            guard let body = try? JSONDecoder().decode(HallBody.self, from: data) else { return nil }
            return .state(body.state, mediaCommand: body.mediaCommand)
        case "preload":
            guard let body = try? JSONDecoder().decode(PreloadBody.self, from: data) else { return nil }
            return .preload(body.assets)
        case "welcome":
            guard let body = try? JSONDecoder().decode(Welcome.self, from: data) else { return nil }
            return .welcome(title: body.title, baseURL: body.baseURL)
        case "error":
            let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
            return .error(body?.message ?? "Ошибка")
        default:
            return nil
        }
    }

    public enum HallUpdate: Sendable, Equatable {
        case welcome(title: String, baseURL: String?)
        case state(HallState, mediaCommand: Int)
        case preload([PreloadItem])
        case error(String)
    }

    private struct Head: Decodable { var t: String }
    private struct HallBody: Decodable { var state: HallState; var mediaCommand: Int }
    private struct PreloadBody: Decodable { var assets: [PreloadItem] }
    private struct ErrorBody: Decodable { var message: String }
}
