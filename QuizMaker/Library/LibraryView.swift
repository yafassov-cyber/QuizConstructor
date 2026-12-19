import SwiftUI
import SwiftData
import QuizKit

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Quiz.createdAt, order: .reverse) private var quizzes: [Quiz]
    @State private var path: [Route] = []
    @State private var quizToDelete: Quiz?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if quizzes.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("Квизы")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        path.append(.builder)
                    } label: {
                        Label("Новый квиз", systemImage: "plus")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                destination(for: route)
            }
            .qzScreenBackground()
        }
        .confirmationDialog(
            "Удалить квиз?",
            isPresented: Binding(get: { quizToDelete != nil }, set: { if !$0 { quizToDelete = nil } }),
            presenting: quizToDelete
        ) { quiz in
            Button("Удалить «\(quiz.title)»", role: .destructive) {
                context.delete(quiz)
                quizToDelete = nil
            }
            Button("Отмена", role: .cancel) { quizToDelete = nil }
        } message: { _ in
            Text("Вопросы и медиа удалятся без возможности восстановления.")
        }
    }

    // MARK: - Список

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(quizzes) { quiz in
                    QuizRow(quiz: quiz)
                        .contentShape(RoundedRectangle(cornerRadius: QZRadius.card))
                        .onTapGesture { open(quiz) }
                        .contextMenu { actions(for: quiz) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { open(quiz) }
                }
            }
            .padding(20)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func actions(for quiz: Quiz) -> some View {
        switch quiz.status {
        case .draft:
            Button("Продолжить генерацию", systemImage: "sparkles") { path.append(.exchange(quiz)) }
        case .reviewing:
            Button("Продолжить утверждение", systemImage: "checklist") { path.append(.review(quiz)) }
        case .ready:
            Button("Играть", systemImage: "play.fill") { path.append(.play(quiz)) }
            Button("Изменить отбор", systemImage: "checklist") { path.append(.review(quiz)) }
        }
        Button("Дублировать", systemImage: "plus.square.on.square") {
            context.insert(quiz.duplicate())
        }
        Divider()
        Button("Удалить", systemImage: "trash", role: .destructive) { quizToDelete = quiz }
    }

    /// Основное действие по тапу зависит от статуса.
    private func open(_ quiz: Quiz) {
        switch quiz.status {
        case .draft: path.append(.exchange(quiz))
        case .reviewing: path.append(.review(quiz))
        case .ready: path.append(.play(quiz))
        }
    }

    // MARK: - Пустое состояние

    private var emptyState: some View {
        VStack(spacing: 20) {
            Text("Здесь будут ваши квизы")
                .font(QZFont.display(24))
                .foregroundStyle(QZColor.text)
                .multilineTextAlignment(.center)
            Text("Задайте тему, Claude предложит вопросы, а вы выберете лучшие.")
                .font(QZFont.body())
                .foregroundStyle(QZColor.textMuted)
                .multilineTextAlignment(.center)
            Button("Создать первый квиз") { path.append(.builder) }
                .buttonStyle(.qzPrimary)
        }
        .padding(32)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Навигация

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .builder:
            BuilderView { quiz in
                // Форма заменяется экраном обмена, чтобы «Назад» вёл в библиотеку.
                path = [.exchange(quiz)]
            }
        case .exchange(let quiz):
            ExchangeView(quiz: quiz) {
                path = [.review(quiz)]
            }
        case .review(let quiz):
            ReviewView(quiz: quiz) {
                path = []
            }
        case .play(let quiz):
            PlayView(quiz: quiz)
        }
    }
}

/// Строка библиотеки: название, количество вопросов, сложность, статус, дата.
struct QuizRow: View {
    let quiz: Quiz

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(quiz.title)
                    .font(QZFont.body(17, medium: true))
                    .foregroundStyle(QZColor.text)
                    .lineLimit(2)
                HStack(spacing: 12) {
                    Text(countText).qzLabelStyle()
                    DifficultyIndicator(quiz.difficulty, color: QZColor.textMuted)
                    Text(quiz.createdAt, format: .dateTime.day().month(.abbreviated).year())
                        .qzLabelStyle()
                }
            }
            Spacer(minLength: 8)
            QZChip(quiz.status.title, color: statusColor, isSelected: quiz.status == .ready)
        }
        .qzCard()
    }

    private var countText: String {
        let approved = quiz.approvedQuestions.count
        switch quiz.status {
        case .draft: return "\(quiz.targetCount) \(Plural.questions(quiz.targetCount)) · ждёт ответа Claude"
        case .reviewing: return "Выбрано \(approved) из \(quiz.targetCount)"
        case .ready: return "\(approved) \(Plural.questions(approved))"
        }
    }

    private var statusColor: Color {
        switch quiz.status {
        case .draft: QZColor.textMuted
        case .reviewing: QZColor.warning
        case .ready: QZColor.accent
        }
    }
}

#Preview("Библиотека") {
    LibraryView()
        .modelContainer(PreviewData.container)
        .qzScreenBackground()
}

#Preview("Библиотека — пусто") {
    LibraryView()
        .modelContainer(PreviewData.emptyContainer)
        .qzScreenBackground()
}
