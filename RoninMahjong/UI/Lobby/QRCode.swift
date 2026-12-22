import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// A link that a friend next to you can scan.
struct QRCode: View {
    var text: String

    var body: some View {
        if let image = QRCode.make(text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }

    private static var last: (text: String, image: UIImage)?

    private static func make(_ text: String) -> UIImage? {
        if let last, last.text == text { return last.image }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        let code = UIImage(cgImage: image)
        last = (text, code)
        return code
    }
}
