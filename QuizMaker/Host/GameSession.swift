import Foundation
import SwiftData
import Observation
import QuizKit

/// Идущая игра на устройстве ведущего: движок, тикающий таймер, медиа, проигрывание фрагментов
/// и игровой сервер в локальной сети (телефоны игроков и экраны зала).
/// Звук идёт с одного устройства: либо с ведущего, либо с экранов зала — переключатель на пульте.
@MainActor
@Observable
final class GameSession {
    private(set) var engine: GameEngine
    private(set) var now = Date()
    let player = ClipPlayer()
    let mode: GameMode

    // MARK: Сеть

    enum ServerStatus: Equatable {
        case starting
        case running
        case failed(String)
    }

    struct HallScreen: Identifiable, Equatable {
        let id: GameServer.ClientID
        var loaded = 0
        var total = 0
        var isReady: Bool { loaded >= total }
    }

    let roomCode: String
    private(set) var serverStatus: ServerStatus = .starting
    private(set) var baseURL: String?
    private(set) var halls: [HallScreen] = []
    /// Звук фрагментов — на этом устройстве. Если выключено, пульт показывает видео без звука,
    /// а звук играют экраны зала.
    var soundOnHost = true {
        didSet { player.player.isMuted = !soundOnHost }
    }
    @ObservationIgnored private var server: GameServer?
    @ObservationIgnored private var clients: [GameServer.ClientID: ClientRole] = [:]
    @ObservationIgnored private var lastSent: [GameServer.ClientID: String] = [:]
    @ObservationIgnored private var soundChoiceMade = false
    @ObservationIgnored private var mediaFiles: [UUID: URL] = [:]
    @ObservationIgnored private var mediaExtensions: [UUID: String] = [:]

    private enum ClientRole: Equatable {
        case pending
        case player(UUID)
        case hall
    }

    /// Картинки текущего (и следующего) вопроса, уже уменьшенные до размера экрана.
    private(set) var images: [UUID: CGImage] = [:]
    @ObservationIgnored private let assets: [UUID: MediaAsset]
    @ObservationIgnored private let quizTitle: String
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var preparedIndex: Int?

    init(quiz: Quiz, settings: GameSettings, mode: GameMode = .family, teamNames: [String]) {
        let questions = quiz.approvedQuestions
        var assets: [UUID: MediaAsset] = [:]
        for question in questions {
            for asset in question.media { assets[asset.id] = asset }
        }
        self.assets = assets
        self.quizTitle = quiz.title
        self.mode = mode
        self.roomCode = GameServer.makeRoomCode()
        self.engine = GameEngine(title: quiz.title, questions: questions.map(GameQuestion.init), settings: settings,
                                 mode: mode, teamNames: teamNames)
        for (id, asset) in assets {
            mediaExtensions[id] = MediaFileCache.fileExtension(for: asset.uti)
        }
        startTicker()
    }

    // MARK: - Сервер

    /// Запускает сервер. В «Семье у ТВ» он тоже нужен — для экранов зала (Apple TV, браузер ТВ).
    func openRoom() async {
        guard server == nil else { return }
        serverStatus = .starting
        for (id, asset) in assets {
            if let url = try? asset.fileURL() { mediaFiles[id] = url }
        }
        let server = GameServer(roomCode: roomCode, serviceName: serviceName, media: mediaFiles) { [weak self] event in
            self?.handle(event)
        }
        self.server = server
        do {
            let port = try await server.start(preferredPort: 8080)
            guard let address = LocalNetwork.ipv4Address() else {
                serverStatus = .failed(String(localized: "Нет подключения к Wi‑Fi. Подключите устройство к той же сети, что и телефоны игроков."))
                return
            }
            baseURL = "http://\(address):\(port)"
            serverStatus = .running
        } catch {
            self.server = nil
            serverStatus = .failed(String(localized: "Не удалось открыть комнату: нет доступа к локальной сети. Разрешите его в Настройках."))
        }
    }

    var playURL: String? { baseURL.map { "\($0)/play?room=\(roomCode)" } }
    var hallURL: String? { baseURL.map { "\($0)/hall?room=\(roomCode)" } }

    /// Имя Bonjour-сервиса (видно в списке на Apple TV): «Название · 1234», не длиннее 63 байт.
    private var serviceName: String {
        var title = quizTitle
        let suffix = " · \(roomCode)"
        while (title + suffix).utf8.count > 63 && !title.isEmpty { title.removeLast() }
        return title + suffix
    }

    /// Игроки с отметкой «ответил на текущий вопрос».
    var playerRows: [PlayerRow] {
        let answered = engine.currentIndex.map { engine.answeredTeams(for: $0) } ?? []
        return engine.players.map { player in
            PlayerRow(id: player.id, name: player.name,
                      team: mode == .teams ? engine.team(player.teamID)?.name : nil,
                      isConnected: player.isConnected,
                      hasAnswered: answered.contains(player.teamID))
        }
    }

    struct PlayerRow: Identifiable, Equatable {
        let id: UUID
        let name: String
        let team: String?
        let isConnected: Bool
        let hasAnswered: Bool
    }

    private func handle(_ event: GameServer.Event) {
        switch event {
        case .connected(let id):
            clients[id] = .pending
            push(GameBroadcast.playerMessage(engine: engine, playerID: nil, now: Date()), to: id)

        case .message(let id, let message):
            guard clients[id] != nil else { return }
            handle(message, from: id)

        case .disconnected(let id):
            let role = clients.removeValue(forKey: id)
            lastSent[id] = nil
            switch role {
            case .player(let playerID):
                // Тот же игрок мог уже переподключиться с новым соединением.
                if !clients.values.contains(.player(playerID)) { engine.setConnected(playerID, false) }
            case .hall:
                halls.removeAll { $0.id == id }
            case .pending, nil:
                break
            }
            broadcast()
        }
    }

    private func handle(_ message: ClientMessage, from id: GameServer.ClientID) {
        switch message {
        case .join(_, _, .hall, _):
            clients[id] = .hall
            if !halls.contains(where: { $0.id == id }) {
                halls.append(HallScreen(id: id, total: mediaFiles.count))
            }
            // TODO(решение): как только подключился первый экран зала, звук переходит на него —
            // иначе в комнате звучали бы два устройства. Ведущий может вернуть звук себе переключателем.
            if !soundChoiceMade {
                soundChoiceMade = true
                soundOnHost = false
            }
            push(GameBroadcast.welcome(engine: engine, player: nil, role: .hall, baseURL: baseURL), to: id, dedupe: false)
            push(GameBroadcast.preload(engine: engine, extensions: mediaExtensions), to: id, dedupe: false)
            lastSent[id] = nil
            broadcast()

        case .join(let name, let team, .player, let playerID):
            switch engine.join(name: name ?? "", team: team, playerID: playerID) {
            case .success(let player):
                // Старое соединение того же игрока (вторая вкладка) больше не управляет им.
                for (other, role) in clients where other != id && role == .player(player.id) {
                    clients[other] = .pending
                    lastSent[other] = nil
                }
                clients[id] = .player(player.id)
                lastSent[id] = nil
                push(GameBroadcast.welcome(engine: engine, player: player, role: .player), to: id, dedupe: false)
                broadcast()
            case .failure(let error):
                push(.error(message: error.message), to: id, dedupe: false)
            }

        case .answer(let index, let choice, let text):
            guard case .player(let playerID) = clients[id] else {
                push(.error(message: AnswerError.unknownPlayer.message), to: id, dedupe: false)
                return
            }
            switch engine.submitAnswer(player: playerID, index: index, choice: choice, text: text, at: Date()) {
            case .success:
                broadcast()
            case .failure(let error):
                push(.error(message: error.message), to: id, dedupe: false)
                lastSent[id] = nil
                broadcast()
            }

        case .ready(let loaded, let total):
            if let index = halls.firstIndex(where: { $0.id == id }) {
                halls[index].loaded = loaded
                halls[index].total = total
            }
        }
    }

    /// Каждому клиенту — его экран; одинаковое сообщение повторно не отправляется.
    private func broadcast() {
        guard server != nil else { return }
        let now = Date()
        var hallText: String?
        for (id, role) in clients {
            switch role {
            case .pending:
                push(GameBroadcast.playerMessage(engine: engine, playerID: nil, now: now), to: id)
            case .player(let playerID):
                push(GameBroadcast.playerMessage(engine: engine, playerID: playerID, now: now), to: id)
            case .hall:
                if hallText == nil { hallText = GameBroadcast.hallMessage(engine: engine, now: now).json() }
                send(hallText!, to: id, dedupe: true)
            }
        }
    }

    private func push(_ message: ServerMessage, to id: GameServer.ClientID, dedupe: Bool = true) {
        send(message.json(), to: id, dedupe: dedupe)
    }

    private func send(_ text: String, to id: GameServer.ClientID, dedupe: Bool) {
        if dedupe {
            guard lastSent[id] != text else { return }
            lastSent[id] = text
        }
        server?.send(text, to: id)
    }

    // MARK: - Для экранов

    var hallState: HallState { engine.hallState(at: now) }

    var mediaContext: HallMediaContext {
        HallMediaContext(
            image: { [images] id in images[id] },
            player: player.player,
            isPlaying: player.isPlaying,
            elapsed: player.elapsed,
            clipLength: player.clipLength
        )
    }

    var remainingText: String? {
        engine.remaining(at: now).map { ClipRange.clock($0.rounded(.up)) }
    }

    var currentHasPlayableMedia: Bool {
        guard let question = engine.currentQuestion else { return false }
        return question.draft.type.mediaKind != .image && !question.media.isEmpty
    }

    // MARK: - Действия ведущего

    func start() {
        engine.start(at: Date())
        phaseChanged()
    }

    func advance() {
        let before = engine.phase
        engine.advance(at: Date())
        if engine.phase != before { phaseChanged() }
    }

    func reveal() {
        engine.reveal()
        phaseChanged()
    }

    func togglePause() {
        engine.togglePause(at: Date())
        now = Date()
        broadcast()
    }

    func adjustScore(team: TeamScore.ID, by delta: Double) {
        engine.adjustScore(team: team, by: delta)
        broadcast()
    }

    /// «Включить медиа» / «Повторить медиа»: фрагмент с начала.
    func playMedia() {
        guard let question = engine.currentQuestion, let ref = question.media(inSlot: 0),
              ref.kind != .image, let asset = assets[ref.id], let url = try? asset.fileURL() else { return }
        engine.playMedia()
        let clip = ref.clip ?? ClipRange.defaultRange(for: ref.kind, duration: .greatestFiniteMagnitude) ?? ClipRange(start: 0, end: 15)
        // Пульт играет всегда (картинка видео в превью и на AirPlay), но без звука, если звук — у экранов зала.
        player.player.isMuted = !soundOnHost
        player.play(url, clip: clip)
        broadcast()
    }

    func stopMedia() {
        player.stop()
    }

    func finish() {
        engine.finish()
        phaseChanged()
    }

    /// Итоговая таблица для сохранения (только если считали очки).
    func makeResult() -> GameResult? {
        guard engine.scoringEnabled else { return nil }
        return GameResult(quizTitle: quizTitle, rows: engine.standings.map { GameResultRow(name: $0.name, score: $0.score) })
    }

    func close() {
        ticker?.cancel()
        ticker = nil
        player.reset()
        images = [:]
        server?.stop()
        server = nil
        clients = [:]
        halls = []
    }

    // MARK: - Внутреннее

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.now = Date()
                self.broadcast()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func phaseChanged() {
        now = Date()
        broadcast()
        if engine.phase == .finished {
            // Таймер не нужен, но сервер работает: телефоны и залы показывают итоги, пока ведущий не выйдет.
            player.reset()
            return
        }
        guard let index = engine.currentIndex else {
            player.stop()
            return
        }
        guard index != preparedIndex else { return }
        preparedIndex = index
        prepareQuestion(index)
    }

    /// Новый вопрос: остановить звук, подготовить видео (первый кадр фрагмента) и картинки.
    private func prepareQuestion(_ index: Int) {
        player.reset()
        let question = engine.questions[index]
        if let ref = question.media(inSlot: 0), ref.kind == .video, let asset = assets[ref.id], let url = try? asset.fileURL() {
            player.load(url, at: ref.clipStart ?? 0)
        }

        var next: [UUID: CGImage] = [:]
        let upcoming = [index, index + 1].filter { $0 < engine.questions.count }.map { engine.questions[$0] }
        for ref in upcoming.flatMap(\.media) where ref.kind == .image {
            if let cached = images[ref.id] {
                next[ref.id] = cached
            } else if let asset = assets[ref.id], let image = Thumbnail.make(from: asset.data, maxPixelSize: 1920) {
                next[ref.id] = image
            }
        }
        images = next
    }
}
