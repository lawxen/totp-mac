import CoreImage
import Foundation

public enum QRCodeImage {
    /// CIContext creation is expensive; reuse one thread-safe context.
    private static let context = CIContext()

    /// Returns a crisp QR code for the supplied text. The default scale keeps a
    /// typical otpauth URI at a size that is comfortable to preview and scan.
    public static func make(for text: String, scale: CGFloat = 20) -> CGImage? {
        guard !text.isEmpty,
              let data = text.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(scaled, from: scaled.extent)
    }
}
