import Foundation

/// Фрагмент аудио или видео, который играет в игре.
public struct ClipRange: Sendable, Hashable {
    /// Самый короткий допустимый фрагмент, сек.
    public static let minimumLength: Double = 1

    public var start: Double
    public var end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }

    public var length: Double { end - start }

    /// Фрагмент по умолчанию: аудио 0–30 сек, видео 0–15 сек (но не длиннее файла).
    public static func defaultRange(for kind: MediaKind, duration: Double) -> ClipRange? {
        let preferred: Double
        switch kind {
        case .image: return nil
        case .audio: preferred = 30
        case .video: preferred = 15
        }
        return ClipRange(start: 0, end: max(0, min(preferred, duration)))
    }

    /// Приводит фрагмент к границам файла: 0 ≤ start < end ≤ duration, длина не меньше минимальной.
    public func clamped(toDuration duration: Double) -> ClipRange {
        guard duration > 0 else { return ClipRange(start: 0, end: 0) }
        let minLength = min(Self.minimumLength, duration)
        var end = min(max(self.end, 0), duration)
        var start = min(max(self.start, 0), duration)
        if end - start < minLength {
            // Двигаем конец, а если упёрлись в длину файла — начало.
            end = min(start + minLength, duration)
            start = max(0, end - minLength)
        }
        return ClipRange(start: start, end: end)
    }

    /// «0:18»
    public static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let s = total % 60
        return "\(total / 60):\(s < 10 ? "0" : "")\(s)"
    }

    /// «0:05 – 0:20 · 15 сек»
    public var label: String {
        "\(Self.clock(start)) – \(Self.clock(end)) · \(Int(length.rounded())) сек"
    }
}
