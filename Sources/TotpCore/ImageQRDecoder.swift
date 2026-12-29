import CoreImage
import Foundation

public enum ImageQRDecoder {
    private static let detector: CIDetector? = CIDetector(
        ofType: CIDetectorTypeQRCode,
        context: nil,
        options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
    )

    public static func decode(url: URL) -> String? {
        guard let image = CIImage(contentsOf: url) else { return nil }
        return decode(image: image)
    }

    public static func decode(image: CIImage) -> String? {
        guard let detector else { return nil }

        // Try the upright orientation first, then common EXIF rotations for
        // photos taken with a phone.
        for orientation in [1, 6, 8, 3] {
            let features = detector.features(
                in: image,
                options: [CIDetectorImageOrientation: NSNumber(value: orientation)]
            )
            for case let feature as CIQRCodeFeature in features {
                if let message = feature.messageString, !message.isEmpty {
                    return message
                }
            }
        }
        return nil
    }
}
