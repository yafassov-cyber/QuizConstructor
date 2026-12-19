#if canImport(CoreImage)
import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins

/// QR-код для ссылки на игру (CoreImage `CIQRCodeGenerator`).
public enum QRCode {
    public static func image(for text: String, scale: CGFloat = 12) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: scale, y: scale)) else { return nil }
        // Тёмные модули на светлом фоне — так код уверенно читают все камеры.
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: output.extent)
    }
}
#endif
