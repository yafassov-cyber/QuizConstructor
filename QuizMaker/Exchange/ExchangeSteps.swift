import SwiftUI
import UniformTypeIdentifiers
import QuizKit

/// Три шага обмена: скопировать запрос → получить ответ в Claude → вставить ответ.
/// Используется и для всего квиза, и для замены одного вопроса.
struct ExchangeSteps: View {
    @Bindable var model: ExchangeModel
    @Environment(\.openURL) private var openURL
    @State private var isImportingFile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            copyStep
            waitStep
            pasteStep
            if case .failed(let message) = model.phase {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(QZColor.error)
                    QZFieldMessage(message, color: QZColor.error)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .qzCard()
            }
        }
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: [.json, .plainText]) { result in
            if case .success(let url) = result { model.importFile(url) }
        }
    }

    private var copyStep: some View {
        StepCard(number: 1, title: "Скопировать запрос", isDone: model.didCopy) {
            Text("Приложение собрало запрос с темой, сложностью и распределением по типам.")
                .font(QZFont.body(15))
                .foregroundStyle(QZColor.textMuted)
            HStack(spacing: 12) {
                Button {
                    model.copyPrompt()
                } label: {
                    Label(model.didCopy ? "Скопировано" : "Скопировать запрос",
                          systemImage: model.didCopy ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.qzPrimary)

                Button {
                    openURL(URL(string: "https://claude.ai/new")!)
                } label: {
                    Label("Открыть Claude", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(.qzSecondary)
            }
            DisclosureGroup("Показать запрос") {
                Text(verbatim: model.prompt)
                    .font(QZFont.mono(12))
                    .foregroundStyle(QZColor.textMuted)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
            }
            .font(QZFont.body(14))
            .tint(QZColor.textMuted)
        }
    }

    private var waitStep: some View {
        StepCard(number: 2, title: "Получить ответ", isDone: false) {
            Text("Вставьте запрос в Claude, дождитесь ответа и скопируйте его целиком.")
                .font(QZFont.body(15))
                .foregroundStyle(QZColor.textMuted)
        }
    }

    private var pasteStep: some View {
        StepCard(number: 3, title: "Вставить ответ", isDone: model.isFinished) {
            HStack(spacing: 12) {
                // TODO(решение): системная кнопка вставки подписана «Вставить» и не меняет текст —
                // зато на iOS не появляется запрос разрешения на доступ к буферу.
                PasteButton(payloadType: String.self) { [model] strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in model.paste(text) }
                }
                .buttonBorderShape(.roundedRectangle(radius: QZRadius.control))
                .tint(QZColor.accent)
                .labelStyle(.titleAndIcon)

                Button {
                    isImportingFile = true
                } label: {
                    Label("Импортировать .json", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.qzSecondary)
            }

            Text("или вставьте текст вручную").qzLabelStyle()
            TextEditor(text: $model.responseText)
                .font(QZFont.mono(12))
                .foregroundStyle(QZColor.text)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 160)
                .background(QZColor.background, in: RoundedRectangle(cornerRadius: QZRadius.control))
                .overlay {
                    RoundedRectangle(cornerRadius: QZRadius.control).strokeBorder(QZColor.line, lineWidth: 1)
                }
                .accessibilityLabel(Text("Ответ Claude"))

            Button("Проверить ответ") { model.submit() }
                .buttonStyle(.qzSecondary)
        }
    }
}

/// Карточка шага с номером.
struct StepCard<Content: View>: View {
    let number: Int
    let title: LocalizedStringKey
    let isDone: Bool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(isDone ? QZColor.accent : QZColor.background)
                        .overlay { Circle().strokeBorder(isDone ? QZColor.accent : QZColor.line, lineWidth: 1) }
                    if isDone {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(QZColor.onAccent)
                    } else {
                        Text(verbatim: "\(number)").font(QZFont.mono(13, medium: true)).foregroundStyle(QZColor.text)
                    }
                }
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
                Text("Шаг \(number)").qzLabelStyle()
                Text(title).font(QZFont.body(17, medium: true)).foregroundStyle(QZColor.text)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .qzPanel()
    }
}
