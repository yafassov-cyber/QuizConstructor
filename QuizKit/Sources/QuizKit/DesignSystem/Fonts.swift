#if canImport(SwiftUI)
import SwiftUI
import CoreText

/// Шрифты бренда (OFL, с кириллицей), встроенные в ресурсы пакета.
public enum QZFont {
    static let files = ["Unbounded-Medium", "Inter-Regular", "Inter-Medium", "JetBrainsMono-Regular", "JetBrainsMono-Medium"]

    private static let registration: Void = {
        for name in files {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts") else {
                assertionFailure("Шрифт \(name) не найден в ресурсах QuizKit")
                continue
            }
            // Повторная регистрация возвращает ошибку «уже зарегистрирован» — это не страшно.
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    /// Вызывается один раз при старте приложения (и в Previews).
    public static func registerAll() {
        _ = registration
    }

    /// Заголовки — Unbounded Medium.
    public static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        registerAll()
        return .custom("Unbounded-Medium", size: size, relativeTo: style)
    }

    /// Основной текст — Inter.
    public static func body(_ size: CGFloat = 16, medium: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        registerAll()
        return .custom(medium ? "Inter-Medium" : "Inter-Regular", size: size, relativeTo: style)
    }

    /// Цифры, метки, служебные подписи — JetBrains Mono.
    public static func mono(_ size: CGFloat = 12, medium: Bool = false, relativeTo style: Font.TextStyle = .caption) -> Font {
        registerAll()
        return .custom(medium ? "JetBrainsMono-Medium" : "JetBrainsMono-Regular", size: size, relativeTo: style)
    }
}

public extension View {
    /// Служебная подпись: моно, заглавные, разрядка 0.08em.
    func qzLabelStyle(size: CGFloat = 11, color: Color = QZColor.textMuted) -> some View {
        self
            .font(QZFont.mono(size, medium: true))
            .textCase(.uppercase)
            .tracking(size * 0.08)
            .foregroundStyle(color)
    }
}
#endif
