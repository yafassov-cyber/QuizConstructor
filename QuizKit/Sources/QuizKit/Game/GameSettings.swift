import Foundation

/// Правила игры. Все значения по умолчанию собраны здесь, чтобы их было легко менять.
public struct GameSettings: Sendable, Hashable, Codable {
    public enum Timer: Sendable, Hashable, Codable, CaseIterable, Identifiable {
        case seconds15, seconds30, seconds45, seconds60, off

        public var id: Self { self }

        /// Длительность в секундах; `nil` — без таймера.
        public var duration: Int? {
            switch self {
            case .seconds15: 15
            case .seconds30: 30
            case .seconds45: 45
            case .seconds60: 60
            case .off: nil
            }
        }

        public var title: String { duration.map { "\($0) сек" } ?? "Без таймера" }
    }

    public enum RevealMode: String, Sendable, Hashable, Codable, CaseIterable, Identifiable {
        case afterEachQuestion, atEnd

        public var id: Self { self }

        public var title: String {
            switch self {
            case .afterEachQuestion: "После каждого"
            case .atEnd: "В конце"
            }
        }
    }

    public var timer: Timer
    /// Очки за правильный ответ.
    public var pointsPerCorrect: Double
    public var speedBonusEnabled: Bool
    /// Максимальный бонус за скорость.
    public var maxSpeedBonus: Double
    public var revealMode: RevealMode
    /// Промежуточная таблица результатов каждые N вопросов (и всегда в конце).
    public var leaderboardEvery: Int

    public init(
        timer: Timer = .seconds30,
        pointsPerCorrect: Double = 1,
        speedBonusEnabled: Bool = false,
        maxSpeedBonus: Double = 0.5,
        revealMode: RevealMode = .afterEachQuestion,
        leaderboardEvery: Int = 10
    ) {
        self.timer = timer
        self.pointsPerCorrect = pointsPerCorrect
        self.speedBonusEnabled = speedBonusEnabled
        self.maxSpeedBonus = maxSpeedBonus
        self.revealMode = revealMode
        self.leaderboardEvery = leaderboardEvery
    }

    public static let `default` = GameSettings()

    /// Очки за ответ. `elapsed` — сколько секунд прошло с показа вопроса.
    /// Бонус за скорость убывает линейно от `maxSpeedBonus` до 0 за время таймера.
    public func points(isCorrect: Bool, elapsed: TimeInterval) -> Double {
        guard isCorrect else { return 0 }
        guard speedBonusEnabled, let duration = timer.duration, duration > 0 else { return pointsPerCorrect }
        let remainingShare = max(0, min(1, 1 - elapsed / Double(duration)))
        return pointsPerCorrect + (maxSpeedBonus * remainingShare * 100).rounded() / 100
    }

    /// Нужна ли таблица результатов после вопроса с номером `number` (с 1) из `total`.
    public func showsLeaderboard(afterQuestion number: Int, of total: Int) -> Bool {
        number == total || (leaderboardEvery > 0 && number % leaderboardEvery == 0)
    }
}
