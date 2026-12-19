#if canImport(SwiftUI)
import SwiftUI

public extension Color {
    /// Цвет из 0xRRGGBB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

public enum QZColor {
    public static let background = Color(hex: 0x0D0E12)
    public static let surface    = Color(hex: 0x15171D)
    public static let panel      = Color(hex: 0x12141A)
    public static let line       = Color(hex: 0x23262F)
    public static let lineMuted  = Color(hex: 0x2A2D36)
    public static let text       = Color(hex: 0xF2F3F5)
    public static let textMuted  = Color(hex: 0x8A8F9C)
    public static let error      = Color(hex: 0xFF7A7A)
    public static let warning    = Color(hex: 0xFFB020)
    /// Главный акцент конструктора (лайм, совпадает с цветом «Четыре картинки»).
    public static let accent     = QuestionType.fourImages.accent
    /// Текст на акцентном фоне.
    public static let onAccent   = Color(hex: 0x0D0E12)
}

public extension QuestionType {
    var accent: Color {
        switch self {
        case .fourImages:  Color(hex: 0xC6F432) // лайм, он же главный акцент конструктора
        case .imageChoice: Color(hex: 0x3DD9EB) // бирюза
        case .imageInput:  Color(hex: 0xFF8A4C) // оранжевый
        case .audioChoice: Color(hex: 0xA594FF) // фиолетовый
        case .videoChoice: Color(hex: 0xFF6B9A) // розовый
        }
    }

    /// SF Symbol для метки типа.
    var symbol: String {
        switch self {
        case .fourImages: "square.grid.2x2"
        case .imageChoice: "photo"
        case .imageInput: "character.cursor.ibeam"
        case .audioChoice: "waveform"
        case .videoChoice: "play.rectangle"
        }
    }
}

public enum QZRadius {
    /// Поля и кнопки.
    public static let control: CGFloat = 12
    /// Карточки и медиа.
    public static let card: CGFloat = 16
    /// Панели.
    public static let panel: CGFloat = 18
}

public enum QZMotion {
    /// 150–250 мс, easeOut. При «Уменьшении движения» анимация отключается.
    public static func standard(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.2)
    }
}
#endif
