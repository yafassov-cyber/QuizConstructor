import Foundation

/// Раскладывает проценты по типам в штуки методом наибольшего остатка.
///
/// - Parameters:
///   - total: количество вопросов (≥ 0).
///   - shares: проценты по типам (ожидается сумма 100; при другой сумме доли считаются относительно неё).
/// - Returns: количество по каждому типу из `QuestionType.allCases`; сумма всегда равна `total`
///   (если хотя бы у одного типа доля больше 0); тип с 0% получает 0.
public func distribute(total: Int, shares: [QuestionType: Int]) -> [QuestionType: Int] {
    var result = Dictionary(uniqueKeysWithValues: QuestionType.allCases.map { ($0, 0) })
    let positive = QuestionType.allCases.filter { (shares[$0] ?? 0) > 0 }
    let sum = positive.reduce(0) { $0 + shares[$1]! }
    guard total > 0, sum > 0 else { return result }

    var remainders: [(type: QuestionType, remainder: Int)] = []
    var assigned = 0
    for type in positive {
        let exact = total * shares[type]!
        result[type] = exact / sum
        assigned += exact / sum
        remainders.append((type, exact % sum))
    }

    // Остаток раздаётся по одному типам с наибольшим остатком; при равенстве — в порядке типов.
    // `sorted` в Swift стабилен, поэтому порядок allCases сохраняется для равных остатков.
    let ordered = remainders.sorted { $0.remainder > $1.remainder }
    var leftover = total - assigned
    var index = 0
    while leftover > 0 {
        result[ordered[index % ordered.count].type]! += 1
        leftover -= 1
        index += 1
    }
    return result
}

/// Сколько вопросов просить у Claude, чтобы автору было из чего выбрать.
public func reserveCount(for target: Int) -> Int {
    // ceil(M * 1.5) в целых числах
    min((target * 3 + 1) / 2, QuizRequest.maxReserve)
}
