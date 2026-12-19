#if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Подготовка картинки к хранению: длинная сторона до 1920 px, HEIC (или JPEG, если HEIC недоступен).
/// Метаданные (в том числе геопозиция) не копируются.
public enum ImageProcessor {
    public static let maxPixelSize = 1920
    public static let quality = 0.82

    public struct Result: Sendable {
        public let data: Data
        public let uti: String
    }

    public static func prepare(_ data: Data) throws(MediaError) -> Result {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { throw .unreadableImage }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // учитываем поворот из EXIF
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw .unreadableImage
        }

        for type in [UTType.heic, UTType.jpeg] {
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(destination) {
                return Result(data: output as Data, uti: type.identifier)
            }
        }
        throw .unreadableImage
    }
}
#endif
