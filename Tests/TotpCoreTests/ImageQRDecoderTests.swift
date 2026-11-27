import CoreImage
import Foundation
import Testing
import Vision
@testable import TotpCore

struct ImageQRDecoderTests {
    @Test func decodeGeneratedQRCode() throws {
        let payload = "otpauth://totp/Example:alice@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Example"
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter?.setValue("H", forKey: "inputCorrectionLevel")
        let output = try #require(filter?.outputImage)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))

        #expect(ImageQRDecoder.decode(image: scaled) == payload)
    }

    @Test func visionDetectsBarcodeInGeneratedImage() throws {
        let payload = "otpauth://totp/Example:alice?secret=JBSWY3DPEHPK3PXP&issuer=Example"
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter?.setValue("H", forKey: "inputCorrectionLevel")
        let output = try #require(filter?.outputImage)
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let cgImage = try #require(CIContext().createCGImage(scaled, from: scaled.extent))

        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        try handler.perform([request])
        let values = (request.results ?? []).compactMap(\.payloadStringValue)
        #expect(values.contains(payload))
    }

    @Test func noQRCodeReturnsNil() throws {
        let filter = CIFilter(name: "CIConstantColorGenerator")
        filter?.setValue(CIColor(red: 1, green: 1, blue: 1), forKey: "inputColor")
        let base = try #require(filter?.outputImage)
        let output = base.cropped(to: CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(ImageQRDecoder.decode(image: output) == nil)
    }
}
