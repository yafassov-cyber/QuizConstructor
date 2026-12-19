import Testing
@testable import QuizKit

@Suite("Распределение по типам")
struct DistributionTests {
    private func shares(_ values: [Int]) -> [QuestionType: Int] {
        Dictionary(uniqueKeysWithValues: zip(QuestionType.allCases, values))
    }

    private func counts(_ result: [QuestionType: Int]) -> [Int] {
        QuestionType.allCases.map { result[$0] ?? 0 }
    }

    @Test("30 при (20, 30, 10, 20, 20) даёт (6, 9, 3, 6, 6)")
    func example30() {
        #expect(counts(distribute(total: 30, shares: shares([20, 30, 10, 20, 20]))) == [6, 9, 3, 6, 6])
    }

    @Test("7 при 20% каждому даёт сумму 7")
    func sevenEqual() {
        let result = counts(distribute(total: 7, shares: shares([20, 20, 20, 20, 20])))
        #expect(result.reduce(0, +) == 7)
        #expect(result == [2, 2, 1, 1, 1])
    }

    @Test("1 при (100, 0, 0, 0, 0) даёт (1, 0, 0, 0, 0)")
    func single() {
        #expect(counts(distribute(total: 1, shares: shares([100, 0, 0, 0, 0]))) == [1, 0, 0, 0, 0])
    }

    @Test("Сумма всегда равна total, тип с 0% получает 0", arguments: 0...75)
    func invariants(total: Int) {
        let variants = [[20, 20, 20, 20, 20], [35, 0, 25, 40, 0], [5, 5, 5, 5, 80], [0, 0, 0, 0, 100], [15, 15, 30, 25, 15]]
        for values in variants {
            let result = distribute(total: total, shares: shares(values))
            #expect(result.values.reduce(0, +) == total)
            for (type, share) in shares(values) where share == 0 {
                #expect(result[type] == 0)
            }
        }
    }

    @Test("Все доли нулевые — все нули")
    func allZero() {
        #expect(counts(distribute(total: 10, shares: shares([0, 0, 0, 0, 0]))) == [0, 0, 0, 0, 0])
    }

    @Test("Запас: min(ceil(M × 1.5), 75)")
    func reserve() {
        #expect(reserveCount(for: 1) == 2)
        #expect(reserveCount(for: 2) == 3)
        #expect(reserveCount(for: 7) == 11)
        #expect(reserveCount(for: 30) == 45)
        #expect(reserveCount(for: 49) == 74)
        #expect(reserveCount(for: 50) == 75)
    }
}
