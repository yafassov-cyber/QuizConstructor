import Foundation
import Testing
@testable import QuizKit

@Suite("Ход игры")
struct GameEngineTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    private func questions(_ count: Int, type: QuestionType = .imageChoice) -> [GameQuestion] {
        (0..<count).map { i in
            GameQuestion(draft: QuestionDraft(type: type, difficulty: .medium, prompt: "Вопрос \(i + 1)",
                                              options: ["А", "Б", "В", "Г"], correctIndex: i % 4,
                                              acceptedAnswers: type.isChoice ? [] : ["Ответ"], fact: "Факт \(i + 1)"))
        }
    }

    @Test("30 вопросов от начала до конца: ответ после каждого, таблица после 10 и 20, итоги")
    func fullGameWithTeams() {
        var engine = GameEngine(title: "Квиз", questions: questions(30), teamNames: ["Синие", "Красные", "  "])
        #expect(engine.teams.map(\.name) == ["Синие", "Красные"])
        #expect(engine.phase == .lobby)
        #expect(engine.advanceTitle == "Старт")

        engine.start(at: t0)
        var visited: [GamePhase] = [engine.phase]
        var guardCounter = 0
        while engine.phase != .finished && guardCounter < 200 {
            engine.advance(at: t0)
            visited.append(engine.phase)
            guardCounter += 1
        }
        #expect(engine.phase == .finished)
        #expect(visited.filter { if case .question = $0 { true } else { false } }.count == 30)
        #expect(visited.filter { if case .reveal = $0 { true } else { false } }.count == 30)
        #expect(visited.contains(.leaderboard(afterQuestion: 9)))
        #expect(visited.contains(.leaderboard(afterQuestion: 19)))
        // После последнего вопроса — сразу итоги, без промежуточной таблицы.
        #expect(!visited.contains(.leaderboard(afterQuestion: 29)))
        guard case .leaderboard(let final) = engine.hallState(at: t0) else { Issue.record("Нет итоговой таблицы"); return }
        #expect(final.isFinal)
        #expect(final.title == "Итоги игры")
    }

    @Test("Без команд таблиц нет, в конце — «Игра окончена»")
    func noScoring() {
        var engine = GameEngine(title: "Квиз", questions: questions(12))
        engine.start(at: t0)
        var sawLeaderboard = false
        while engine.phase != .finished {
            engine.advance(at: t0)
            if case .leaderboard = engine.phase { sawLeaderboard = true }
        }
        #expect(!sawLeaderboard)
        #expect(engine.hallState(at: t0) == .waiting(title: "Игра окончена", subtitle: "Спасибо за игру!"))
    }

    @Test("Ответы в конце: вопросы подряд, затем разбор каждого")
    func revealAtEnd() {
        var settings = GameSettings.default
        settings.revealMode = .atEnd
        var engine = GameEngine(title: "Квиз", questions: questions(3), settings: settings)
        engine.start(at: t0)
        #expect(!engine.canReveal)
        engine.reveal()
        #expect(engine.phase == .question(0))
        engine.advance(at: t0)
        #expect(engine.phase == .question(1))
        engine.advance(at: t0)
        engine.advance(at: t0)
        #expect(engine.phase == .review(0))
        guard case .question(let p) = engine.hallState(at: t0) else { Issue.record("Ожидался вопрос"); return }
        #expect(p.reveal?.correctIndex == 0)
        #expect(p.remaining == nil)
        engine.advance(at: t0)
        engine.advance(at: t0)
        #expect(engine.phase == .review(2))
        engine.advance(at: t0)
        #expect(engine.phase == .finished)
    }

    @Test("Таймер: обратный отсчёт, пауза, «время вышло»")
    func timer() {
        var engine = GameEngine(title: "Квиз", questions: questions(2))
        engine.start(at: t0)
        #expect(engine.remaining(at: t0) == 30)
        #expect(engine.remaining(at: t0 + 12) == 18)
        #expect(engine.deadline() == t0 + 30)

        engine.togglePause(at: t0 + 12)
        #expect(engine.isPaused)
        #expect(engine.remaining(at: t0 + 100) == 18)
        #expect(engine.deadline() == nil)
        engine.togglePause(at: t0 + 100)
        #expect(engine.remaining(at: t0 + 100) == 18)
        #expect(engine.deadline() == t0 + 118)

        #expect(engine.isTimeUp(at: t0 + 118))
        guard case .question(let p) = engine.hallState(at: t0 + 120) else { Issue.record("Ожидался вопрос"); return }
        #expect(p.isTimeUp)
        #expect(p.timerText == "0:00")

        engine.reveal()
        #expect(engine.remaining(at: t0 + 120) == nil)
        engine.advance(at: t0 + 200)
        #expect(engine.remaining(at: t0 + 205) == 25)
        #expect(!engine.isPaused)
    }

    @Test("Без таймера: оставшегося времени нет, пауза ничего не делает")
    func noTimer() {
        var settings = GameSettings.default
        settings.timer = .off
        var engine = GameEngine(title: "Квиз", questions: questions(1), settings: settings)
        engine.start(at: t0)
        #expect(engine.remaining(at: t0 + 1000) == nil)
        engine.togglePause(at: t0)
        #expect(!engine.isPaused)
    }

    @Test("Очки: +1 / −1, таблица по убыванию")
    func scores() {
        var engine = GameEngine(title: "Квиз", questions: questions(1), teamNames: ["Синие", "Красные", "Зелёные"])
        let ids = engine.teams.map(\.id)
        engine.adjustScore(team: ids[1], by: 1)
        engine.adjustScore(team: ids[1], by: 1)
        engine.adjustScore(team: ids[2], by: 1)
        engine.adjustScore(team: ids[0], by: -1)
        #expect(engine.standings.map(\.name) == ["Красные", "Зелёные", "Синие"])
        #expect(engine.standings.map(\.scoreText) == ["2", "1", "-1"])
        #expect(TeamScore(name: "X", score: 2.5).scoreText == "2,5")
    }

    @Test("Медиа включается только у аудио и видео с файлом")
    func mediaCommand() {
        var engine = GameEngine(title: "Квиз", questions: questions(1, type: .imageChoice))
        engine.start(at: t0)
        engine.playMedia()
        #expect(engine.mediaCommand == 0)

        let audio = GameQuestion(draft: QuestionDraft(type: .audioChoice, difficulty: .easy, prompt: "Звук",
                                                      options: ["А", "Б", "В", "Г"], correctIndex: 0),
                                 media: [MediaRef(id: UUID(), kind: .audio, slot: 0, clipStart: 0, clipEnd: 30)])
        var withAudio = GameEngine(title: "Квиз", questions: [audio])
        withAudio.start(at: t0)
        withAudio.playMedia()
        withAudio.playMedia()
        #expect(withAudio.mediaCommand == 2)
    }

    @Test("Представление вопроса: счётчик, таймер, ответ скрыт до показа")
    func presentation() {
        var engine = GameEngine(title: "Квиз", questions: questions(30))
        engine.start(at: t0)
        for _ in 0..<12 { engine.advance(at: t0) } // 6 вопросов с ответами
        #expect(engine.phase == .question(6))
        guard case .question(let p) = engine.hallState(at: t0 + 11.5) else { Issue.record("Ожидался вопрос"); return }
        #expect(p.counterText == "Вопрос 07 / 30")
        #expect(p.timerText == "0:19")
        #expect(p.reveal == nil)
        engine.reveal()
        guard case .question(let r) = engine.hallState(at: t0) else { Issue.record("Ожидался вопрос"); return }
        #expect(r.reveal?.correctIndex == 6 % 4)
        #expect(r.reveal?.fact == "Факт 7")
    }

    @Test("Завершить игру досрочно")
    func finishEarly() {
        var engine = GameEngine(title: "Квиз", questions: questions(5))
        engine.start(at: t0)
        engine.finish()
        #expect(engine.phase == .finished)
        engine.advance(at: t0)
        #expect(engine.phase == .finished)
    }

    @Test("Подписи основной кнопки")
    func titles() {
        var engine = GameEngine(title: "Квиз", questions: questions(11), teamNames: ["А"])
        engine.start(at: t0)
        #expect(engine.advanceTitle == "Показать ответ")
        for _ in 0..<19 { engine.advance(at: t0) }
        #expect(engine.phase == .reveal(9))
        #expect(engine.advanceTitle == "Промежуточные итоги")
        engine.advance(at: t0)
        engine.advance(at: t0)
        engine.advance(at: t0)
        #expect(engine.phase == .reveal(10))
        #expect(engine.advanceTitle == "К итогам")
    }

    @Test("Ответ для ведущего")
    func answerText() {
        let q = questions(2)
        #expect(q[1].answerText == "B — Б")
        let input = GameQuestion(draft: QuestionDraft(type: .imageInput, difficulty: .easy, prompt: "?", acceptedAnswers: ["Хаус", "House"]))
        #expect(input.answerText == "Хаус")
    }
}
