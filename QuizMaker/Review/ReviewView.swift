import SwiftUI
import SwiftData
import QuizKit

/// Шаг 2: утверждение вопросов.
struct ReviewView: View {
    let quiz: Quiz
    /// Квиз сохранён со статусом «Готов».
    var onSaved: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var media = MediaController()
    @State private var filterType: QuestionType?
    @State private var onlyMissingMedia = false
    @State private var editing: Question?
    @State private var replacing: Question?
    @State private var attemptedSave = false
    @State private var missingMedia: [ReviewItem] = []

    var body: some View {
        let summary = quiz.reviewSummary
        let items = quiz.reviewItems
        let visibleIDs = Set(ReviewSummary.filter(items, type: filterType, onlyMissingMedia: onlyMissingMedia).map(\.id))
        let visible = quiz.sortedQuestions.filter { visibleIDs.contains($0.id) }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header(summary)
                filters(items)
                if visible.isEmpty {
                    Text("Под этот фильтр вопросов нет.")
                        .font(QZFont.body())
                        .foregroundStyle(QZColor.textMuted)
                        .padding(.vertical, 24)
                }
                ForEach(visible) { question in
                    ReviewQuestionCard(
                        question: question,
                        onToggle: { toggle(question) },
                        onEdit: { editing = question },
                        onReplace: { replacing = question }
                    )
                }
            }
            .padding(24)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { saveBar(summary) }
        .navigationTitle("Утверждение")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .qzScreenBackground()
        .sheet(item: $editing) { QuestionEditorView(question: $0) }
        .sheet(item: $replacing) { ReplaceQuestionSheet(question: $0, quiz: quiz) }
        .fileImporter(
            isPresented: Binding(get: { media.fileTarget != nil }, set: { if !$0 { media.fileTarget = nil } }),
            allowedContentTypes: media.allowedTypes
        ) { result in
            media.handleFile(result)
        }
        .alert(
            "Не удалось прикрепить файл",
            isPresented: Binding(get: { media.errorMessage != nil }, set: { if !$0 { media.errorMessage = nil } })
        ) {
            Button("Понятно", role: .cancel) { media.errorMessage = nil }
        } message: {
            Text(verbatim: media.errorMessage ?? "")
        }
        .confirmationDialog(
            "У выбранных вопросов нет медиа",
            isPresented: Binding(get: { !missingMedia.isEmpty }, set: { if !$0 { missingMedia = [] } }),
            titleVisibility: .visible
        ) {
            Button("Сохранить всё равно") { finishSave() }
            Button("Прикрепить файлы", role: .cancel) {
                missingMedia = []
                onlyMissingMedia = true
                filterType = nil
            }
        } message: {
            Text(verbatim: missingMediaMessage)
        }
        .environment(media)
        .onAppear { media.context = context }
    }

    // MARK: - Шапка

    private func header(_ summary: ReviewSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Шаг 2 · Утверждение").qzLabelStyle()
            Text(verbatim: quiz.title)
                .font(QZFont.display(26))
                .foregroundStyle(QZColor.text)
            Text(verbatim: summary.counterText)
                .font(QZFont.mono(22, medium: true))
                .foregroundStyle(summary.selected == summary.target ? QZColor.accent : QZColor.text)
                .contentTransition(.numericText())
            VStack(alignment: .leading, spacing: 4) {
                ForEach(summary.relevantTypes) { type in
                    let progress = summary.byType[type]
                    HStack(spacing: 8) {
                        Circle().fill(type.accent).frame(width: 6, height: 6)
                        Text(verbatim: summary.typeHint(for: type))
                            .font(QZFont.body(13))
                            .foregroundStyle(progress?.selected == progress?.target ? QZColor.text : QZColor.textMuted)
                    }
                }
            }
        }
    }

    private func filters(_ items: [ReviewItem]) -> some View {
        let counts = ReviewSummary.counts(items)
        return VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { setFilter(nil) } label: {
                        QZChip("Все", count: items.count, isSelected: filterType == nil)
                    }
                    ForEach(QuestionType.allCases) { type in
                        if (counts[type] ?? 0) > 0 {
                            Button { setFilter(filterType == type ? nil : type) } label: {
                                QZChip(type.title, count: counts[type], color: type.accent, isSelected: filterType == type)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            Toggle("Только с недостающими медиа", isOn: $onlyMissingMedia)
                .toggleStyle(.switch)
                .tint(QZColor.accent)
                .font(QZFont.body(14))
                .foregroundStyle(QZColor.text)
                .fixedSize()
        }
    }

    // MARK: - Сохранение

    private func saveBar(_ summary: ReviewSummary) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: summary.counterText)
                    .font(QZFont.mono(14, medium: true))
                    .foregroundStyle(QZColor.text)
                if attemptedSave, let hint = summary.selectionHint {
                    QZFieldMessage(hint, color: QZColor.warning)
                } else {
                    Text("Выбор сохраняется автоматически").font(QZFont.body(12)).foregroundStyle(QZColor.textMuted)
                }
            }
            Spacer()
            Button("Сохранить квиз") { save(summary) }
                .buttonStyle(.qzPrimary)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(QZColor.panel)
        .overlay(alignment: .top) { Rectangle().fill(QZColor.line).frame(height: 1) }
    }

    private func save(_ summary: ReviewSummary) {
        attemptedSave = true
        switch summary.saveDecision {
        case .adjustSelection:
            break // подсказка «Выберите ещё N» / «Снимите отметку с N» видна в панели
        case .confirmMissingMedia(let items):
            missingMedia = items
        case .save:
            finishSave()
        }
    }

    private func finishSave() {
        missingMedia = []
        quiz.status = .ready
        try? context.save()
        onSaved()
    }

    private var missingMediaMessage: String {
        let lines = missingMedia.prefix(8).map { "• \($0.prompt)" }
        let more = missingMedia.count > 8 ? "\n…и ещё \(missingMedia.count - 8)" : ""
        return lines.joined(separator: "\n") + more + "\n\nВ игре такие вопросы покажутся без медиа."
    }

    // MARK: - Выбор

    private func toggle(_ question: Question) {
        withAnimation(QZMotion.standard(reduceMotion: reduceMotion)) {
            question.isApproved.toggle()
        }
        // Изменённый готовый квиз снова требует сохранения.
        if quiz.status == .ready { quiz.status = .reviewing }
        try? context.save()
    }

    private func setFilter(_ type: QuestionType?) {
        withAnimation(QZMotion.standard(reduceMotion: reduceMotion)) { filterType = type }
    }
}

#Preview("Утверждение") {
    NavigationStack {
        ReviewView(quiz: PreviewData.insertedQuiz()) {}
    }
    .modelContainer(PreviewData.emptyContainer)
}
