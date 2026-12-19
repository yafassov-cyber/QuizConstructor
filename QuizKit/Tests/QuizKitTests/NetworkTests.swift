import Foundation
import Testing
@testable import QuizKit

@Suite("HTTP и WebSocket")
struct NetworkTests {
    @Test("SHA-1 на известных значениях")
    func sha1() {
        func hex(_ s: String) -> String { SHA1.hash(Array(s.utf8)).map { String(format: "%02x", $0) }.joined() }
        #expect(hex("") == "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        #expect(hex("abc") == "a9993e364706816aba3e25717850c26c9cd0d89d")
        #expect(hex(String(repeating: "a", count: 1000)) == "291e9a6c66994949b57ba5e650361e98fc36b1ba")
    }

    @Test("Ключ рукопожатия из RFC 6455")
    func acceptKey() {
        #expect(WebSocket.acceptKey(for: "dGhlIHNhbXBsZSBub25jZQ==") == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
    }

    @Test("Разбор запроса: путь, параметры, заголовки, апгрейд")
    func parseRequest() throws {
        let raw = "GET /ws?room=4821&name=%D0%90%D0%BD%D1%8F HTTP/1.1\r\nHost: 192.168.1.10:8080\r\nUpgrade: websocket\r\nConnection: keep-alive, Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\nхвост"
        let (request, length) = try #require(HTTPRequest.parse(Array(raw.utf8)))
        #expect(request.method == "GET")
        #expect(request.path == "/ws")
        #expect(request.query["room"] == "4821")
        #expect(request.query["name"] == "Аня")
        #expect(request.header("Host") == "192.168.1.10:8080")
        #expect(request.isWebSocketUpgrade)
        #expect(length == raw.utf8.count - "хвост".utf8.count)
        #expect(HTTPRequest.parse(Array("GET / HTTP/1.1\r\nHost: x\r\n".utf8)) == nil)
    }

    @Test("Ответ содержит Content-Length")
    func response() {
        let text = String(decoding: HTTPResponse.text(404, "Not Found", "нет").data, as: UTF8.self)
        #expect(text.hasPrefix("HTTP/1.1 404 Not Found\r\n"))
        #expect(text.contains("Content-Length: 6\r\n"))
        #expect(text.hasSuffix("\r\n\r\nнет"))
    }

    @Test("Range: обычный, открытый, суффикс, за пределами")
    func ranges() {
        #expect(ByteRange.parse("bytes=0-499", fileSize: 1000) == .success(ByteRange(start: 0, end: 499)))
        #expect(ByteRange.parse("bytes=500-", fileSize: 1000) == .success(ByteRange(start: 500, end: 999)))
        #expect(ByteRange.parse("bytes=-200", fileSize: 1000) == .success(ByteRange(start: 800, end: 999)))
        #expect(ByteRange.parse("bytes=900-5000", fileSize: 1000) == .success(ByteRange(start: 900, end: 999)))
        #expect(ByteRange.parse("bytes=1000-", fileSize: 1000) == .failure(ByteRange.RangeError()))
        #expect(ByteRange.parse(nil, fileSize: 1000) == nil)
        #expect(ByteRange.parse("items=1-2", fileSize: 1000) == nil)
        #expect(ByteRange(start: 0, end: 499).length == 500)
    }

    @Test("Кадры: маскированный от клиента, ответ сервера, длинные, неполные")
    func frames() throws {
        let message = "{\"t\":\"answer\",\"index\":7,\"choice\":2}"
        let masked = WebSocket.encodeMasked(.init(opcode: .text, payload: Array(message.utf8)))
        let (frame, length) = try #require(try WebSocket.decode(masked))
        #expect(frame.text == message)
        #expect(frame.opcode == .text)
        #expect(length == masked.count)
        #expect(try WebSocket.decode(Array(masked.prefix(5))) == nil)

        let long = String(repeating: "я", count: 40_000) // 80 000 байт — 64-битная длина
        let server = Array(WebSocket.text(long))
        #expect(server[1] == 127)
        let medium = Array(WebSocket.text(String(repeating: "a", count: 300)))
        #expect(medium[1] == 126)
        #expect(try WebSocket.decode(medium)?.frame.text?.count == 300)

        let tooBig = WebSocket.encodeMasked(.init(opcode: .text, payload: Array(repeating: 0x61, count: 70_000)))
        #expect(throws: WebSocket.DecodeError.tooLarge) { try WebSocket.decode(tooBig) }
    }

    @Test("Сообщения клиента")
    func clientMessages() throws {
        let id = UUID()
        #expect(try ClientMessage.decode(#"{"t":"join","name":"Аня","team":"Синие","role":"player","playerId":"\#(id.uuidString)"}"#)
                == .join(name: "Аня", team: "Синие", role: .player, playerID: id))
        #expect(try ClientMessage.decode(#"{"t":"join","role":"hall"}"#) == .join(name: nil, team: nil, role: .hall, playerID: nil))
        #expect(try ClientMessage.decode(#"{"t":"answer","index":7,"choice":2}"#) == .answer(index: 7, choice: 2, text: nil))
        #expect(try ClientMessage.decode(#"{"t":"answer","index":7,"text":"Нью-Йорк"}"#) == .answer(index: 7, choice: nil, text: "Нью-Йорк"))
        #expect(throws: ClientMessage.DecodeError.invalid) { try ClientMessage.decode("not json") }
        #expect(throws: ClientMessage.DecodeError.invalid) { try ClientMessage.decode(#"{"t":"answer"}"#) }
    }

    @Test("Состояние зала проходит туда и обратно через JSON")
    func hallRoundTrip() throws {
        let presentation = QuestionPresentation(
            questionID: UUID(), index: 2, total: 10, type: .audioChoice, difficulty: .hard, prompt: "Звук?",
            options: ["А", "Б", "В", "Г"], media: [MediaRef(id: UUID(), kind: .audio, slot: 0, clipStart: 5, clipEnd: 20)],
            remaining: 12, timerDuration: 30, isPaused: false, reveal: nil, answeredCount: 2, participantCount: 4)
        for state in [HallState.question(presentation),
                      .waiting(title: "Квиз", subtitle: "Скоро"),
                      .leaderboard(LeaderboardPresentation(title: "Итоги", rows: [TeamScore(name: "Синие", score: 3)], isFinal: true))] {
            let json = ServerMessage.hall(state: state, mediaCommand: 3).json()
            #expect(ServerMessage.decodeHall(json) == .state(state, mediaCommand: 3))
        }
        let id = UUID()
        let assets = [ServerMessage.PreloadItem(id: id, kind: .image, path: GameBroadcast.mediaPath(id: id, ext: "heic"))]
        #expect(assets[0].path == "/media/\(id.uuidString).heic")
        #expect(ServerMessage.decodeHall(ServerMessage.preload(assets: assets).json()) == .preload(assets))
        let welcome = ServerMessage.Welcome(role: .hall, playerId: nil, name: nil, team: nil, mode: .teams, title: "Квиз",
                                            baseURL: "http://192.168.1.10:8080")
        #expect(ServerMessage.decodeHall(ServerMessage.welcome(welcome).json()) == .welcome(title: "Квиз", baseURL: "http://192.168.1.10:8080"))
    }

    @Test("JSON сообщений сервера")
    func serverJSON() throws {
        let json = ServerMessage.locked(index: 3, answered: true).json()
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(object["t"] as? String == "locked")
        #expect(object["index"] as? Int == 3)
        #expect(ServerMessage.error(message: "Нет").json().contains(#""message":"Нет""#))
    }
}

@Suite("Игра с телефонов")
struct PlayersGameTests {
    let t0 = Date(timeIntervalSince1970: 2_000_000)

    private func questions() -> [GameQuestion] {
        [
            GameQuestion(draft: QuestionDraft(type: .imageChoice, difficulty: .easy, prompt: "Выбор",
                                              options: ["А", "Б", "В", "Г"], correctIndex: 1)),
            GameQuestion(draft: QuestionDraft(type: .imageInput, difficulty: .easy, prompt: "Город?",
                                              acceptedAnswers: ["Нью-Йорк", "NY"])),
        ]
    }

    @Test("«Сотрудники»: вход, переподключение, уникальные имена")
    func individualJoin() throws {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .individual)
        let anya = try engine.join(name: " Аня ", team: nil, playerID: nil).get()
        #expect(anya.name == "Аня")
        #expect(engine.teams.map(\.name) == ["Аня"])
        #expect(engine.join(name: "аня", team: nil, playerID: nil) == .failure(.nameTaken))
        #expect(engine.join(name: "  ", team: nil, playerID: nil) == .failure(.emptyName))
        engine.setConnected(anya.id, false)
        #expect(engine.player(anya.id)?.isConnected == false)
        let again = try engine.join(name: "", team: nil, playerID: anya.id).get()
        #expect(again.id == anya.id)
        #expect(engine.player(anya.id)?.isConnected == true)
        #expect(engine.players.count == 1)
    }

    @Test("«Семья у ТВ» не принимает игроков")
    func familyRejects() {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .family)
        #expect(engine.join(name: "Аня", team: nil, playerID: nil) == .failure(.notAccepting))
    }

    @Test("«Кафе»: одна команда — один капитан")
    func teamsJoin() throws {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .teams)
        let captain = try engine.join(name: "Аня", team: "Синие", playerID: nil).get()
        #expect(engine.join(name: "Боря", team: "синие", playerID: nil) == .failure(.teamHasCaptain("Синие")))
        #expect(engine.join(name: "Боря", team: "", playerID: nil) == .failure(.emptyTeam))
        let other = try engine.join(name: "Боря", team: "Красные", playerID: nil).get()
        #expect(captain.teamID != other.teamID)
        #expect(engine.teams.map(\.name) == ["Синие", "Красные"])
    }

    @Test("Отключившегося игрока или капитана можно заменить без сохранённого id")
    func takeover() throws {
        var people = GameEngine(title: "Квиз", questions: questions(), mode: .individual)
        let anya = try people.join(name: "Аня", team: nil, playerID: nil).get()
        people.setConnected(anya.id, false)
        #expect(try people.join(name: "АНЯ", team: nil, playerID: nil).get().id == anya.id)
        #expect(people.players.count == 1)

        var cafe = GameEngine(title: "Квиз", questions: questions(), mode: .teams)
        let captain = try cafe.join(name: "Аня", team: "Синие", playerID: nil).get()
        cafe.setConnected(captain.id, false)
        let next = try cafe.join(name: "Боря", team: "синие", playerID: nil).get()
        #expect(next.id == captain.id)
        #expect(next.name == "Боря")
        #expect(cafe.teams.count == 1)
    }

    @Test("Ответы: один раз, только текущий вопрос, не после дедлайна; очки при показе ответа")
    func answersAndScoring() throws {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .individual)
        let anya = try engine.join(name: "Аня", team: nil, playerID: nil).get()
        let borya = try engine.join(name: "Боря", team: nil, playerID: nil).get()
        let vera = try engine.join(name: "Вера", team: nil, playerID: nil).get()

        #expect(engine.submitAnswer(player: anya.id, index: 0, choice: 1, text: nil, at: t0) == .failure(.notCurrentQuestion))
        engine.start(at: t0)
        #expect(try engine.submitAnswer(player: anya.id, index: 0, choice: 1, text: nil, at: t0 + 5).get().isCorrect)
        #expect(engine.submitAnswer(player: anya.id, index: 0, choice: 2, text: nil, at: t0 + 6) == .failure(.alreadyAnswered))
        #expect(try !engine.submitAnswer(player: borya.id, index: 0, choice: 3, text: nil, at: t0 + 7).get().isCorrect)
        #expect(engine.submitAnswer(player: vera.id, index: 0, choice: nil, text: nil, at: t0 + 8) == .failure(.invalidAnswer))
        #expect(engine.submitAnswer(player: vera.id, index: 0, choice: 1, text: nil, at: t0 + 31) == .failure(.timeIsUp))
        #expect(engine.submitAnswer(player: UUID(), index: 0, choice: 1, text: nil, at: t0) == .failure(.unknownPlayer))
        #expect(engine.answeredTeams(for: 0) == [anya.teamID, borya.teamID])

        // До показа ответа очки не видны.
        #expect(engine.teams.allSatisfy { $0.score == 0 })
        engine.reveal()
        #expect(engine.team(anya.teamID)?.score == 1)
        #expect(engine.team(borya.teamID)?.score == 0)

        engine.advance(at: t0 + 40)
        #expect(try engine.submitAnswer(player: vera.id, index: 1, choice: nil, text: "нью йорк", at: t0 + 45).get().isCorrect)
        #expect(try !engine.submitAnswer(player: borya.id, index: 1, choice: nil, text: "Бостон", at: t0 + 45).get().isCorrect)
        engine.reveal()
        engine.reveal() // повторный показ не начисляет очки дважды
        #expect(engine.team(vera.teamID)?.score == 1)
        #expect(engine.standings.map(\.name) == ["Аня", "Вера", "Боря"])
    }

    @Test("Бонус за скорость")
    func speedBonus() throws {
        var settings = GameSettings.default
        settings.speedBonusEnabled = true
        var engine = GameEngine(title: "Квиз", questions: questions(), settings: settings, mode: .individual)
        let anya = try engine.join(name: "Аня", team: nil, playerID: nil).get()
        engine.start(at: t0)
        _ = engine.submitAnswer(player: anya.id, index: 0, choice: 1, text: nil, at: t0 + 15)
        engine.reveal()
        #expect(engine.team(anya.teamID)?.score == 1.25)
    }

    @Test("«Кафе»: капитан отвечает за команду")
    func captainAnswers() throws {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .teams)
        let captain = try engine.join(name: "Аня", team: "Синие", playerID: nil).get()
        engine.start(at: t0)
        _ = engine.submitAnswer(player: captain.id, index: 0, choice: 1, text: nil, at: t0 + 3)
        engine.reveal()
        #expect(engine.teams.first?.name == "Синие")
        #expect(engine.teams.first?.score == 1)
    }

    @Test("Экран игрока на каждой фазе")
    func playerMessages() throws {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .individual)
        let anya = try engine.join(name: "Аня", team: nil, playerID: nil).get()

        guard case .lobby(let lobby) = GameBroadcast.playerMessage(engine: engine, playerID: anya.id, now: t0) else {
            Issue.record("Ожидалось лобби"); return
        }
        #expect(lobby.players.map(\.name) == ["Аня"])

        engine.start(at: t0)
        guard case .question(let q) = GameBroadcast.playerMessage(engine: engine, playerID: anya.id, now: t0 + 10) else {
            Issue.record("Ожидался вопрос"); return
        }
        #expect(q.type == "image_choice")
        #expect(q.remaining == 20)
        #expect(q.deadline == (t0 + 30).timeIntervalSince1970)
        #expect(!q.answered)

        _ = engine.submitAnswer(player: anya.id, index: 0, choice: 2, text: nil, at: t0 + 11)
        guard case .question(let answered) = GameBroadcast.playerMessage(engine: engine, playerID: anya.id, now: t0 + 12) else {
            Issue.record("Ожидался вопрос"); return
        }
        #expect(answered.answered)
        #expect(answered.choice == 2)

        #expect(GameBroadcast.playerMessage(engine: engine, playerID: anya.id, now: t0 + 31) == .locked(index: 0, answered: true))

        engine.reveal()
        guard case .reveal(let reveal) = GameBroadcast.playerMessage(engine: engine, playerID: anya.id, now: t0 + 32) else {
            Issue.record("Ожидался ответ"); return
        }
        #expect(reveal.correctIndex == 1)
        #expect(reveal.you == ServerMessage.YourResult(answered: true, correct: false, points: 0))
        #expect(reveal.scores.first?.isYou == true)

        engine.finish()
        guard case .results(let results) = GameBroadcast.playerMessage(engine: engine, playerID: anya.id, now: t0) else {
            Issue.record("Ожидались итоги"); return
        }
        #expect(results.final)
    }

    @Test("Экран зала показывает, сколько ответили")
    func hallAnsweredCount() throws {
        var engine = GameEngine(title: "Квиз", questions: questions(), mode: .individual)
        let anya = try engine.join(name: "Аня", team: nil, playerID: nil).get()
        _ = try engine.join(name: "Боря", team: nil, playerID: nil).get()
        #expect(engine.hallState(at: t0) == .waiting(title: "Квиз", subtitle: "Подключились: 2"))
        engine.start(at: t0)
        _ = engine.submitAnswer(player: anya.id, index: 0, choice: 1, text: nil, at: t0 + 1)
        guard case .question(let p) = engine.hallState(at: t0 + 2) else { Issue.record("Ожидался вопрос"); return }
        #expect(p.answeredText == "Ответили 1 из 2")
        #expect(GameBroadcast.preload(engine: engine) == .preload(assets: []))
    }
}
