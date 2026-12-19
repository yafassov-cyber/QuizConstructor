import SwiftUI
import SwiftData
import QuizKit

/// «Заменить»: короткий запрос к Claude на один вопрос того же типа.
struct ReplaceQuestionSheet: View {
    let question: Question

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var model: ExchangeModel

    init(question: Question, quiz: Quiz) {
        self.question = question
        let others = quiz.sortedQuestions.filter { $0.id != question.id }.map(\.prompt)
        self._model = State(initialValue: ExchangeModel(job: .replacement(question.draft, quiz.request, existingPrompts: others)))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Заменить вопрос").qzLabelStyle()
                            QuestionTypeTag(question.type)
                        }
                        Text(verbatim: "«\(question.prompt)»")
                            .font(QZFont.body(17, medium: true))
                            .foregroundStyle(QZColor.text)
                    }
                    ExchangeSteps(model: model)
                    if case .replaced(let draft) = model.phase {
                        replacement(draft)
                    }
                }
                .padding(24)
            }
            .qzScreenBackground()
            .navigationTitle("Замена вопроса")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 700)
        #endif
    }

    private func replacement(_ draft: QuestionDraft) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Новый вопрос").qzLabelStyle(color: QZColor.accent)
            QuestionContent(draft: draft)
            if !question.media.isEmpty {
                QZFieldMessage("Файлы, прикреплённые к старому вопросу, будут удалены.", color: QZColor.warning)
            }
            Button("Заменить карточку") { apply(draft) }
                .buttonStyle(.qzPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .qzCard()
    }

    private func apply(_ draft: QuestionDraft) {
        MediaAttacher.removeAllMedia(of: question, context: context)
        question.draft = draft
        try? context.save()
        dismiss()
    }
}
