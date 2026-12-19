import SwiftUI
import ImageIO

/// Уменьшенная копия картинки для списка (не держим в памяти полноразмерные кадры).
enum Thumbnail {
    static func make(from data: Data, maxPixelSize: Int = 480) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
