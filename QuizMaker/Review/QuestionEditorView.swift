import SwiftUI
import SwiftData
import QuizKit

/// Модальная форма «Редактировать»: все поля вопроса.
struct QuestionEditorView: View {
    let question: Question

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var draft: QuestionDraft
    @State private var problems: [String] = []

    init(question: Question) {
        self.question = question
        var draft = question.draft
        if draft.type.isChoice {
            draft.options = Array((draft.options + Array(repeating: "", count: 4)).prefix(4))
        } else if draft.acceptedAnswers.isEmpty {
            draft.acceptedAnswers = [""]
        }
        self._draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Тип и сложность") {
                    Picker("Тип", selection: $draft.type) {
                        ForEach(QuestionType.allCases) { Text(verbatim: $0.title).tag($0) }
                    }
                    Picker("Сложность", selection: $draft.difficulty) {
                        ForEach(Difficulty.allCases) { Text(verbatim: $0.title).tag($0) }
                    }
                    if willDropMedia {
                        Text("Прикреплённые файлы не подходят новому типу и будут удалены.")
                            .font(QZFont.body(13))
                            .foregroundStyle(QZColor.warning)
                    }
                }

                Section("Вопрос") {
                    TextField("Текст вопроса", text: $draft.prompt, axis: .vertical)
                        .lineLimit(2...6)
                }

                if draft.type.isChoice {
                    Section {
                        ForEach(0..<4, id: \.self) { index in
                            HStack(spacing: 10) {
                                Button {
                                    draft.correctIndex = index
                                } label: {
                                    Image(systemName: draft.correctIndex == index ? "largecircle.fill.circle" : "circle")
                                        .foregroundStyle(draft.correctIndex == index ? draft.type.accent : QZColor.textMuted)
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Сделать вариант \(MediaSection.letters[index]) правильным"))
                                TextField(draft.type == .fourImages ? "Описание картинки \(MediaSection.letters[index])"
                                                                    : "Вариант \(MediaSection.letters[index])",
                                          text: option(index))
                            }
                        }
                    } header: {
                        Text(draft.type == .fourImages ? "Подписи картинок" : "Варианты ответа")
                    } footer: {
                        Text("Отметьте кружком правильный вариант.")
                    }
                } else {
                    Section {
                        ForEach(draft.acceptedAnswers.indices, id: \.self) { index in
                            HStack {
                                TextField(index == 0 ? "Правильный ответ" : "Другое написание", text: answer(index))
                                if draft.acceptedAnswers.count > 1 {
                                    Button {
                                        draft.acceptedAnswers.remove(at: index)
                                    } label: {
                                        Image(systemName: "minus.circle.fill").foregroundStyle(QZColor.error)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(Text("Удалить вариант"))
                                }
                            }
                        }
                        Button("Добавить вариант написания", systemImage: "plus") {
                            draft.acceptedAnswers.append("")
                        }
                    } header: {
                        Text("Допустимые ответы")
                    } footer: {
                        Text("Регистр, буква «ё» и мелкие опечатки при проверке не учитываются.")
                    }
                }

                Section("Пояснение и источник") {
                    TextField("Короткий факт к ответу", text: optional(\.fact), axis: .vertical)
                        .lineLimit(1...4)
                    TextField("Ссылка на источник (https://)", text: optional(\.sourceURL))
                        #if os(iOS)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                }

                Section("Медиа") {
                    TextField("Что приложить", text: optional(\.mediaHint), axis: .vertical)
                        .lineLimit(1...4)
                    TextField("Ссылка-подсказка (https://)", text: optional(\.mediaLinkHint))
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                }

                if !problems.isEmpty {
                    Section {
                        ForEach(problems, id: \.self) { problem in
                            Label { Text(verbatim: problem) } icon: { Image(systemName: "exclamationmark.circle") }
                                .foregroundStyle(QZColor.error)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .qzScreenBackground()
            .navigationTitle("Редактировать вопрос")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .onChange(of: draft.type) { _, type in
                if type.isChoice {
                    draft.options = Array((draft.options + Array(repeating: "", count: 4)).prefix(4))
                } else if draft.acceptedAnswers.isEmpty {
                    draft.acceptedAnswers = [""]
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { save() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 640)
        #endif
    }

    private var willDropMedia: Bool {
        question.media.contains { $0.kind != draft.type.mediaKind || $0.slot >= draft.type.mediaSlots }
    }

    private func save() {
        problems = QuestionValidator.problems(draft)
        guard problems.isEmpty else { return }
        question.draft = draft.normalized()
        MediaAttacher.removeIncompatibleMedia(of: question, context: context)
        try? context.save()
        dismiss()
    }

    // MARK: - Привязки

    private func option(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < draft.options.count ? draft.options[index] : "" },
            set: { value in
                while draft.options.count <= index { draft.options.append("") }
                draft.options[index] = value
            }
        )
    }

    private func answer(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < draft.acceptedAnswers.count ? draft.acceptedAnswers[index] : "" },
            set: { value in
                guard index < draft.acceptedAnswers.count else { return }
                draft.acceptedAnswers[index] = value
            }
        )
    }

    private func optional(_ keyPath: WritableKeyPath<QuestionDraft, String?>) -> Binding<String> {
        Binding(
            get: { draft[keyPath: keyPath] ?? "" },
            set: { draft[keyPath: keyPath] = $0 }
        )
    }
}

#Preview("Редактирование") {
    QuestionEditorView(question: PreviewData.insertedQuiz().sortedQuestions[0])
        .modelContainer(PreviewData.emptyContainer)
}
