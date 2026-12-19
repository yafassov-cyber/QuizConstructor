import Foundation
import Observation
import QuizKit

@MainActor
@Observable
final class BuilderModel {
    var form: RequestForm
    /// После первой попытки генерации ошибки показываются у всех полей.
    private(set) var attemptedSubmit = false

    init(form: RequestForm = RequestForm()) {
        self.form = form
    }

    /// Ошибка, которую показать под полем прямо сейчас.
    /// Количество и сумма процентов проверяются на лету; тема и подкатегория — после нажатия кнопки,
    /// чтобы пустая форма не встречала автора красным.
    func visibleError(for field: RequestField) -> String? {
        switch field {
        case .count:
            // TODO(решение): пустое поле не подсвечиваем, пока автор его стирает и печатает заново.
            if !attemptedSubmit && form.countText.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
            return form.error(for: .count)
        case .shares:
            return form.error(for: .shares)
        case .topic, .subcategory:
            return attemptedSubmit ? form.error(for: field) : nil
        }
    }

    /// Нажатие «Сгенерировать вопросы»: запрос или первое ошибочное поле.
    func submit() -> Result<QuizRequest, FieldError> {
        attemptedSubmit = true
        if let request = form.makeRequest() { return .success(request) }
        return .failure(FieldError(field: form.firstInvalidField ?? .count))
    }

    struct FieldError: Error {
        let field: RequestField
    }

    func setEqualShares() {
        form.shares = RequestForm.equalShares
    }

    /// Значение для степпера: текущее корректное число или ближайшая граница.
    var stepperValue: Int {
        get {
            if let count = form.count { return count }
            let digits = Int(form.countText.trimmingCharacters(in: .whitespaces)) ?? 0
            return min(max(digits, QuizRequest.countRange.lowerBound), QuizRequest.countRange.upperBound)
        }
        set { form.countText = String(newValue) }
    }
}
