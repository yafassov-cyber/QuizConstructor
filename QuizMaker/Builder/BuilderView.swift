import SwiftUI
import SwiftData
import QuizKit

/// Шаг 1: форма запроса.
struct BuilderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = BuilderModel()
    @State private var isWide = false
    @FocusState private var focus: RequestField?

    /// Квиз создан — переходим к обмену с Claude.
    var onCreated: (Quiz) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    columns
                    generateSection(proxy: proxy)
                }
                .padding(24)
                .frame(maxWidth: 1100, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 760 } action: { isWide = $0 }
        }
        .navigationTitle("Новый квиз")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .qzScreenBackground()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Шаг 1 · Запрос").qzLabelStyle()
            Text("О чём будет квиз?")
                .font(QZFont.display(28))
                .foregroundStyle(QZColor.text)
        }
    }

    @ViewBuilder
    private var columns: some View {
        if isWide {
            HStack(alignment: .top, spacing: 20) {
                parameters.frame(maxWidth: .infinity)
                types.frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: 20) {
                parameters
                types
            }
        }
    }

    // MARK: - Левая колонка: параметры

    private var parameters: some View {
        VStack(alignment: .leading, spacing: 20) {
            QZTextField("Тема", placeholder: "Например, Фильмы", text: $model.form.topic,
                        error: model.visibleError(for: .topic))
                .focused($focus, equals: .topic)
                .id(RequestField.topic)

            QZTextField("Подкатегория", placeholder: "Например, Сериалы 2000-х", text: $model.form.subcategory,
                        error: model.visibleError(for: .subcategory))
                .focused($focus, equals: .subcategory)
                .id(RequestField.subcategory)

            countField.id(RequestField.count)

            VStack(alignment: .leading, spacing: 8) {
                Text("Сложность").qzLabelStyle()
                DifficultyPicker(selection: $model.form.difficulty)
            }
        }
        .qzPanel()
    }

    private var countField: some View {
        let error = model.visibleError(for: .count)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Количество вопросов").qzLabelStyle()
            HStack(spacing: 12) {
                TextField("1–50", text: $model.form.countText)
                    .textFieldStyle(.plain)
                    .font(QZFont.mono(18, medium: true))
                    .foregroundStyle(QZColor.text)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .focused($focus, equals: .count)
                    .padding(.horizontal, 14)
                    .frame(width: 110, height: 44)
                    .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.control))
                    .overlay {
                        RoundedRectangle(cornerRadius: QZRadius.control)
                            .strokeBorder(error == nil ? QZColor.line : QZColor.error, lineWidth: error == nil ? 1 : 2)
                    }
                    .accessibilityLabel(Text("Количество вопросов"))
                #if !os(tvOS)
                Stepper("Количество вопросов", value: $model.stepperValue, in: QuizRequest.countRange)
                    .labelsHidden()
                #endif
                Spacer()
            }
            if let error {
                QZFieldMessage(error, color: QZColor.error)
            }
        }
    }

    // MARK: - Правая колонка: типы вопросов

    private var types: some View {
        let counts = model.form.countsByType
        return VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Типы вопросов").qzLabelStyle()
                Spacer()
                Text(verbatim: "\(model.form.sharesSum)%")
                    .font(QZFont.mono(13, medium: true))
                    .foregroundStyle(model.form.sharesSum == 100 ? QZColor.textMuted : QZColor.warning)
                Button("Поровну") {
                    withAnimation(QZMotion.standard(reduceMotion: reduceMotion)) { model.setEqualShares() }
                }
                .buttonStyle(.qzSecondary)
            }
            ForEach(QuestionType.allCases) { type in
                ShareSlider(
                    type: type,
                    percent: Binding(get: { model.form.shares[type] ?? 0 }, set: { model.form.shares[type] = $0 }),
                    count: counts[type] ?? 0
                )
            }
            if let warning = model.visibleError(for: .shares) {
                QZFieldMessage(warning, color: QZColor.warning)
            }
        }
        .qzPanel()
        .id(RequestField.shares)
    }

    // MARK: - Кнопка

    private func generateSection(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Кнопка никогда не disabled: при ошибках фокус переходит на первое ошибочное поле.
            Button {
                generate(proxy: proxy)
            } label: {
                Label("Сгенерировать вопросы", systemImage: "sparkles")
                    .frame(maxWidth: isWide ? nil : .infinity)
            }
            .buttonStyle(.qzPrimary)
            .keyboardShortcut(.defaultAction)

            if let hint = model.form.reserveHint {
                Text(verbatim: hint)
                    .font(QZFont.body(14))
                    .foregroundStyle(QZColor.textMuted)
            }
        }
    }

    private func generate(proxy: ScrollViewProxy) {
        switch model.submit() {
        case .success(let request):
            let quiz = Quiz(topic: request.topic, subcategory: request.subcategory, targetCount: request.targetCount,
                            difficulty: request.difficulty, typeShares: request.shares, status: .draft)
            context.insert(quiz)
            onCreated(quiz)
        case .failure(let error):
            withAnimation(QZMotion.standard(reduceMotion: reduceMotion)) {
                proxy.scrollTo(error.field, anchor: .top)
            }
            // У слайдеров нет текстового фокуса — для них достаточно прокрутки.
            focus = error.field == .shares ? nil : error.field
        }
    }
}

#Preview("Форма запроса") {
    NavigationStack {
        BuilderView { _ in }
    }
    .modelContainer(PreviewData.emptyContainer)
}
