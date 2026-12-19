import Foundation

/// Русские формы множественного числа для строк, которые собираются в логике пакета.
public enum Plural {
    /// 1 вопрос, 2 вопроса, 5 вопросов
    public static func form(_ n: Int, one: String, few: String, many: String) -> String {
        let n100 = abs(n) % 100, n10 = abs(n) % 10
        if (11...14).contains(n100) { return many }
        switch n10 {
        case 1: return one
        case 2...4: return few
        default: return many
        }
    }

    public static func questions(_ n: Int) -> String { form(n, one: "вопрос", few: "вопроса", many: "вопросов") }
}
