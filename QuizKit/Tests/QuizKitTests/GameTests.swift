import Testing
@testable import QuizKit

@Suite("Проверка текстового ответа")
struct AnswerCheckerTests {
    @Test("Нормализация: регистр, ё→е, пунктуация, пробелы")
    func normalize() {
        #expect(AnswerChecker.normalize("  Нью-Йорк!! ") == "нью йорк")
        #expect(AnswerChecker.normalize("Ёжик в «тумане»") == "ежик в тумане")
        #expect(AnswerChecker.normalize("...") == "")
    }

    @Test("Точное совпадение после нормализации", arguments: ["нью йорк", "НЬЮ-ЙОРК", "Нью - Йорк.", "ny"])
    func exact(answer: String) {
        #expect(AnswerChecker.isCorrect(answer, accepted: ["Нью-Йорк", "NY"]))
    }

    @Test("Короткие ответы (≤ 6) прощают 1 опечатку")
    func shortTolerance() {
        #expect(AnswerChecker.isCorrect("Хаус", accepted: ["Хаус"]))
        #expect(AnswerChecker.isCorrect("Хауз", accepted: ["Хаус"]))
        #expect(AnswerChecker.isCorrect("Хас", accepted: ["Хаус"]))
        #expect(!AnswerChecker.isCorrect("Хоз", accepted: ["Хаус"]))
        #expect(AnswerChecker.isCorrect("тардис", accepted: ["ТАРДИС"]))
    }

    @Test("Длинные ответы (> 6) прощают 2 опечатки")
    func longTolerance() {
        #expect(AnswerChecker.isCorrect("Скрантон", accepted: ["Скрэнтон"]))
        #expect(AnswerChecker.isCorrect("Скрентан", accepted: ["Скрэнтон"]))
        #expect(AnswerChecker.isCorrect("Скрнтн", accepted: ["Скрэнтон"]))
        #expect(!AnswerChecker.isCorrect("Скрн", accepted: ["Скрэнтон"]))
        #expect(!AnswerChecker.isCorrect("Бостон", accepted: ["Скрэнтон"]))
        #expect(AnswerChecker.isCorrect("остатся в живых", accepted: ["Остаться в живых"]))
    }

    @Test("Ё и е считаются одинаковыми")
    func yo() {
        #expect(AnswerChecker.isCorrect("Лёгкий", accepted: ["легкий"]))
    }

    @Test("Пустой ответ неверен")
    func empty() {
        #expect(!AnswerChecker.isCorrect("   ", accepted: ["Хаус"]))
        #expect(!AnswerChecker.isCorrect("Хаус", accepted: []))
    }

    @Test("Левенштейн")
    func levenshtein() {
        #expect(AnswerChecker.levenshtein("котик", "скотина") == 3)
        #expect(AnswerChecker.levenshtein("", "abc") == 3)
        #expect(AnswerChecker.levenshtein("abc", "abc") == 0)
        #expect(AnswerChecker.levenshtein("abcdef", "uvwxyz", limit: 2) == 3)
    }
}

@Suite("Настройки игры")
struct GameSettingsTests {
    @Test("Значения по умолчанию из раздела 9.4")
    func defaults() {
        let settings = GameSettings.default
        #expect(settings.timer == .seconds30)
        #expect(settings.pointsPerCorrect == 1)
        #expect(settings.speedBonusEnabled == false)
        #expect(settings.revealMode == .afterEachQuestion)
        #expect(settings.leaderboardEvery == 10)
    }

    @Test("Очки: 1 за правильный, бонус за скорость до +0,5")
    func points() {
        var settings = GameSettings.default
        #expect(settings.points(isCorrect: true, elapsed: 3) == 1)
        #expect(settings.points(isCorrect: false, elapsed: 3) == 0)
        settings.speedBonusEnabled = true
        #expect(settings.points(isCorrect: true, elapsed: 0) == 1.5)
        #expect(settings.points(isCorrect: true, elapsed: 15) == 1.25)
        #expect(settings.points(isCorrect: true, elapsed: 40) == 1)
        settings.timer = .off
        #expect(settings.points(isCorrect: true, elapsed: 0) == 1)
    }

    @Test("Таблица после каждых 10 вопросов и в конце")
    func leaderboard() {
        let settings = GameSettings.default
        #expect(settings.showsLeaderboard(afterQuestion: 10, of: 30))
        #expect(!settings.showsLeaderboard(afterQuestion: 11, of: 30))
        #expect(settings.showsLeaderboard(afterQuestion: 25, of: 25))
    }
}

@Suite("Типы и склонения")
struct EnumsTests {
    @Test("wireName ↔ QuestionType")
    func wireNames() {
        for type in QuestionType.allCases {
            #expect(QuestionType(wireName: type.wireName) == type)
        }
        #expect(QuestionType(wireName: " Image_Choice ") == .imageChoice)
        #expect(QuestionType(wireName: "true_false") == nil)
    }

    @Test("Склонение слова «вопрос»", arguments: [(1, "вопрос"), (2, "вопроса"), (5, "вопросов"), (11, "вопросов"), (21, "вопрос"), (24, "вопроса"), (112, "вопросов")])
    func plural(n: Int, word: String) {
        #expect(Plural.questions(n) == word)
    }
}
