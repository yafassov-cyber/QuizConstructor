import SwiftUI
import SwiftData
import QuizKit

/// Обмен с Claude для всего квиза.
struct ExchangeView: View {
    let quiz: Quiz
    var onImported: () -> Void

    @Environment(\.modelContext) private var context
    @State private var model: ExchangeModel

    init(quiz: Quiz, onImported: @escaping () -> Void) {
        self.quiz = quiz
        self.onImported = onImported
        self._model = State(initialValue: ExchangeModel(job: .full(quiz.request)))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Обмен с Claude").qzLabelStyle()
                    Text(verbatim: quiz.title)
                        .font(QZFont.display(26))
                        .foregroundStyle(QZColor.text)
                    Text(verbatim: "Claude подготовит \(quiz.request.reserve) \(Plural.questions(quiz.request.reserve)) с запасом — вы отберёте \(quiz.targetCount)")
                        .font(QZFont.body(14))
                        .foregroundStyle(QZColor.textMuted)
                }
                ExchangeSteps(model: model)
                if case .imported(let report) = model.phase {
                    ImportReportView(report: report) { save(report) }
                }
            }
            .padding(24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Обмен с Claude")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .qzScreenBackground()
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func save(_ report: ImportReport) {
        // Повторный импорт заменяет прежний набор вопросов.
        for question in quiz.questions { context.delete(question) }
        quiz.questions = report.questions.enumerated().map { Question(order: $0.offset, draft: $0.element) }
        quiz.status = .reviewing
        try? context.save()
        onImported()
    }
}

/// Отчёт об импорте: сколько импортировано, что пропущено, предупреждения.
struct ImportReportView: View {
    let report: ImportReport
    var onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(QZColor.accent)
                Text(verbatim: report.summary).font(QZFont.body(17, medium: true)).foregroundStyle(QZColor.text)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(QuestionType.allCases) { type in
                        QZChip(type.title, count: report.countsByType[type] ?? 0, color: type.accent)
                    }
                }
            }

            if !report.skipped.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Пропущены").qzLabelStyle(color: QZColor.error)
                    ForEach(report.skipped, id: \.number) { item in
                        QZFieldMessage(item.message, color: QZColor.textMuted)
                    }
                }
            }
            if !report.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Обратите внимание").qzLabelStyle(color: QZColor.warning)
                    ForEach(report.warnings, id: \.self) { warning in
                        QZFieldMessage(warning, color: QZColor.warning)
                    }
                }
            }
            Button("Перейти к утверждению", action: onContinue)
                .buttonStyle(.qzPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .qzCard()
    }
}

#Preview("Обмен с Claude") {
    NavigationStack {
        ExchangeView(quiz: PreviewData.makeQuiz(status: .draft)) {}
    }
    .modelContainer(PreviewData.emptyContainer)
}

#Preview("Отчёт об импорте") {
    ImportReportView(
        report: ImportReport(
            questions: PreviewData.questions,
            skipped: [SkippedQuestion(number: 4, reason: "нужно ровно 4 варианта ответа, а пришло 3")],
            warnings: ["В ответе 3 вопроса вместо 45 — попросите Claude дописать недостающие или продолжите с этими"]
        )
    ) {}
    .padding()
    .qzScreenBackground()
}
