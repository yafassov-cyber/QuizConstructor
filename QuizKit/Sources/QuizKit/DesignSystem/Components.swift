#if canImport(SwiftUI)
import SwiftUI

// MARK: - Кнопки

public struct QZButtonStyle: ButtonStyle {
    public enum Kind: Sendable { case primary, secondary, destructive }

    var kind: Kind
    var accent: Color

    public init(_ kind: Kind = .primary, accent: Color = QZColor.accent) {
        self.kind = kind
        self.accent = accent
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(QZFont.body(16, medium: true))
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: QZRadius.control))
            .overlay {
                RoundedRectangle(cornerRadius: QZRadius.control)
                    .strokeBorder(kind == .primary ? .clear : QZColor.line, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(RoundedRectangle(cornerRadius: QZRadius.control))
    }

    private var foreground: Color {
        switch kind {
        case .primary: QZColor.onAccent
        case .secondary: QZColor.text
        case .destructive: QZColor.error
        }
    }

    private var background: Color {
        switch kind {
        case .primary: accent
        case .secondary, .destructive: QZColor.surface
        }
    }
}

public extension ButtonStyle where Self == QZButtonStyle {
    static var qzPrimary: QZButtonStyle { QZButtonStyle(.primary) }
    static var qzSecondary: QZButtonStyle { QZButtonStyle(.secondary) }
    static var qzDestructive: QZButtonStyle { QZButtonStyle(.destructive) }
}

// MARK: - Поле ввода

/// Поле с подписью, рамкой и текстом ошибки.
public struct QZTextField: View {
    let label: LocalizedStringKey
    let placeholder: LocalizedStringKey
    @Binding var text: String
    let error: String?

    public init(_ label: LocalizedStringKey, placeholder: LocalizedStringKey = "", text: Binding<String>, error: String? = nil) {
        self.label = label
        self.placeholder = placeholder
        self._text = text
        self.error = error
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).qzLabelStyle()
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(QZFont.body())
                .foregroundStyle(QZColor.text)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.control))
                .overlay {
                    RoundedRectangle(cornerRadius: QZRadius.control)
                        .strokeBorder(error == nil ? QZColor.line : QZColor.error, lineWidth: error == nil ? 1 : 2)
                }
            if let error {
                QZFieldMessage(error, color: QZColor.error)
            }
        }
    }
}

/// Текст ошибки или предупреждения под полем.
public struct QZFieldMessage: View {
    let text: String
    let color: Color

    public init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }

    public var body: some View {
        // Текст приходит готовым из логики QuizKit (уже на русском).
        Text(verbatim: text)
            .font(QZFont.body(13))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Чип

public struct QZChip: View {
    let title: String
    let count: Int?
    let color: Color
    let isSelected: Bool

    public init(_ title: String, count: Int? = nil, color: Color = QZColor.accent, isSelected: Bool = false) {
        self.title = title
        self.count = count
        self.color = color
        self.isSelected = isSelected
    }

    public var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(verbatim: title).font(QZFont.mono(11, medium: true)).textCase(.uppercase).tracking(0.9)
            if let count {
                Text(verbatim: "\(count)").font(QZFont.mono(11)).foregroundStyle(QZColor.textMuted)
            }
        }
        .foregroundStyle(isSelected ? color : QZColor.text)
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(isSelected ? color.opacity(0.10) : QZColor.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(isSelected ? color : QZColor.line, lineWidth: 1) }
    }
}

/// Цветная метка типа вопроса: «02 · КАРТИНКА + 4 ОТВЕТА».
public struct QuestionTypeTag: View {
    let type: QuestionType

    public init(_ type: QuestionType) { self.type = type }

    public var body: some View {
        QZChip("\(type.number) · \(type.title)", color: type.accent, isSelected: true)
            .accessibilityLabel(Text(verbatim: type.title))
    }
}

// MARK: - Индикатор сложности

/// Три вертикальных деления; закрашено 1–3.
public struct DifficultyIndicator: View {
    let difficulty: Difficulty
    let color: Color

    public init(_ difficulty: Difficulty, color: Color = QZColor.accent) {
        self.difficulty = difficulty
        self.color = color
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(1...3, id: \.self) { level in
                RoundedRectangle(cornerRadius: 1)
                    .fill(level <= difficulty.level ? color : QZColor.lineMuted)
                    .frame(width: 4, height: 6 + CGFloat(level) * 3)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Сложность: \(difficulty.title)"))
    }
}

// MARK: - Сегменты сложности

public struct DifficultyPicker: View {
    @Binding var selection: Difficulty
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(selection: Binding<Difficulty>) { self._selection = selection }

    public var body: some View {
        HStack(spacing: 8) {
            ForEach(Difficulty.allCases) { level in
                let isSelected = level == selection
                Button {
                    withAnimation(QZMotion.standard(reduceMotion: reduceMotion)) { selection = level }
                } label: {
                    HStack(spacing: 8) {
                        DifficultyIndicator(level, color: isSelected ? QZColor.accent : QZColor.textMuted)
                        Text(verbatim: level.title).font(QZFont.body(15, medium: true))
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(isSelected ? QZColor.text : QZColor.textMuted)
                    .background(isSelected ? QZColor.accent.opacity(0.10) : QZColor.surface,
                                in: RoundedRectangle(cornerRadius: QZRadius.control))
                    .overlay {
                        RoundedRectangle(cornerRadius: QZRadius.control)
                            .strokeBorder(isSelected ? QZColor.accent : QZColor.line, lineWidth: isSelected ? 2 : 1)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: QZRadius.control))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

// MARK: - Слайдер доли типа

/// Слайдер с шагом 5%: метка типа, процент и пересчёт в штуки.
public struct ShareSlider: View {
    let type: QuestionType
    @Binding var percent: Int
    let count: Int

    public init(type: QuestionType, percent: Binding<Int>, count: Int) {
        self.type = type
        self._percent = percent
        self.count = count
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                QuestionTypeTag(type)
                Spacer()
                Text(verbatim: "\(percent)%").font(QZFont.mono(14, medium: true)).foregroundStyle(QZColor.text)
                Text(verbatim: "· \(count) шт.").font(QZFont.mono(13)).foregroundStyle(QZColor.textMuted)
            }
            #if os(tvOS)
            // На tvOS слайдера нет — степпер-кнопки.
            HStack {
                Button("−5%") { percent = max(0, percent - RequestForm.shareStep) }
                Button("+5%") { percent = min(100, percent + RequestForm.shareStep) }
            }
            #else
            Slider(
                value: Binding(get: { Double(percent) }, set: { percent = Int($0.rounded()) }),
                in: 0...100,
                step: Double(RequestForm.shareStep)
            )
            .tint(type.accent)
            .accessibilityLabel(Text(verbatim: type.title))
            .accessibilityValue(Text("\(percent)%, \(count) шт."))
            #endif
        }
    }
}

// MARK: - Карточка и панель

public extension View {
    /// Карточка: фон surface, линия 1 pt, скругление 16.
    func qzCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(QZColor.surface, in: RoundedRectangle(cornerRadius: QZRadius.card))
            .overlay { RoundedRectangle(cornerRadius: QZRadius.card).strokeBorder(QZColor.line, lineWidth: 1) }
    }

    /// Панель: фон panel, линия 1 pt, скругление 18.
    func qzPanel(padding: CGFloat = 20) -> some View {
        self
            .padding(padding)
            .background(QZColor.panel, in: RoundedRectangle(cornerRadius: QZRadius.panel))
            .overlay { RoundedRectangle(cornerRadius: QZRadius.panel).strokeBorder(QZColor.line, lineWidth: 1) }
    }

    /// Тёмный фон экрана.
    func qzScreenBackground() -> some View {
        self
            .background(QZColor.background.ignoresSafeArea())
            .preferredColorScheme(.dark)
    }
}

// MARK: - Previews

#Preview("Компоненты") {
    @Previewable @State var text = "Фильмы"
    @Previewable @State var bad = "51"
    @Previewable @State var difficulty = Difficulty.medium
    @Previewable @State var percent = 20

    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            Text("Дизайн-система").font(QZFont.display(28)).foregroundStyle(QZColor.text)
            QZTextField("Тема", placeholder: "Например, Фильмы", text: $text)
            QZTextField("Количество вопросов", text: $bad, error: "Количество вопросов должно быть не более 50")
            DifficultyPicker(selection: $difficulty)
            ShareSlider(type: .imageChoice, percent: $percent, count: 6)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(QuestionType.allCases) { QuestionTypeTag($0) }
            }
            HStack {
                Button("Сгенерировать вопросы") {}.buttonStyle(.qzPrimary)
                Button("Поровну") {}.buttonStyle(.qzSecondary)
                Button("Удалить") {}.buttonStyle(.qzDestructive)
            }
            Text("Карточка").foregroundStyle(QZColor.text).frame(maxWidth: .infinity, alignment: .leading).qzCard()
        }
        .padding(24)
    }
    .qzScreenBackground()
}
#endif
