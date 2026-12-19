import Testing
@testable import QuizKit

@Suite("Форма запроса")
struct RequestFormTests {
    private var valid: RequestForm {
        RequestForm(topic: "  Фильмы ", subcategory: "Сериалы 2000-х", countText: "30")
    }

    @Test("Корректная форма даёт запрос с обрезанными пробелами")
    func validForm() throws {
        let request = try #require(valid.makeRequest())
        #expect(request.topic == "Фильмы")
        #expect(request.targetCount == 30)
        #expect(request.reserve == 45)
        #expect(valid.firstInvalidField == nil)
    }

    @Test("51 — «не более 50» и запрос не создаётся")
    func tooMany() {
        var form = valid
        form.countText = "51"
        #expect(form.error(for: .count) == "Количество вопросов должно быть не более 50")
        #expect(form.makeRequest() == nil)
        #expect(form.firstInvalidField == .count)
    }

    @Test("Огромное число тоже «не более 50»")
    func hugeNumber() {
        var form = valid
        form.countText = "99999999999999999999999"
        #expect(form.error(for: .count) == "Количество вопросов должно быть не более 50")
    }

    @Test("Пусто, 0, отрицательное, дробное, текст — «от 1 до 50»", arguments: ["", "  ", "0", "-3", "12.5", "12,5", "десять", "1e2"])
    func invalidCount(text: String) {
        var form = valid
        form.countText = text
        #expect(form.error(for: .count) == "Укажите от 1 до 50 вопросов")
        #expect(form.makeRequest() == nil)
    }

    @Test("Границы 1 и 50 допустимы", arguments: ["1", "50", " 25 "])
    func bounds(text: String) {
        var form = valid
        form.countText = text
        #expect(form.error(for: .count) == nil)
    }

    @Test("Сумма ≠ 100% блокирует генерацию")
    func sharesSum() {
        var form = valid
        form.shares[.fourImages] = 25
        #expect(form.sharesSum == 105)
        #expect(form.error(for: .shares) == "Сумма должна быть ровно 100%")
        #expect(form.makeRequest() == nil)
    }

    @Test("«Поровну» — по 20%")
    func equal() {
        #expect(RequestForm.equalShares.values.allSatisfy { $0 == 20 })
        #expect(RequestForm.equalShares.count == 5)
    }

    @Test("Тема и подкатегория: длина после обрезки пробелов")
    func lengths() {
        var form = valid
        form.topic = " Ф "
        #expect(form.error(for: .topic) != nil)
        form.topic = String(repeating: "я", count: 61)
        #expect(form.error(for: .topic) != nil)
        form.topic = String(repeating: "я", count: 60)
        #expect(form.error(for: .topic) == nil)
        form.subcategory = String(repeating: "я", count: 81)
        #expect(form.error(for: .subcategory) != nil)
    }

    @Test("Фокус — на первое сверху ошибочное поле")
    func firstInvalid() {
        let form = RequestForm(topic: "", subcategory: "", countText: "51")
        #expect(form.firstInvalidField == .topic)
        #expect(form.errors.count == 3)
    }

    @Test("Штуки пересчитываются на лету, подсказка с запасом")
    func liveCounts() {
        var form = valid
        form.shares = [.fourImages: 20, .imageChoice: 30, .imageInput: 10, .audioChoice: 20, .videoChoice: 20]
        #expect(form.countsByType[.imageChoice] == 9)
        #expect(form.reserveHint == "Claude подготовит 45 вопросов с запасом — вы отберёте 30")
        form.countText = "1"
        #expect(form.reserveHint == "Claude подготовит 2 вопроса с запасом — вы отберёте 1")
        form.countText = "abc"
        #expect(form.countsByType.values.allSatisfy { $0 == 0 })
        #expect(form.reserveHint == nil)
    }
}
