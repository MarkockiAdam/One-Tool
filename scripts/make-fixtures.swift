// Creates sample files for the UI smoke test: swift scripts/make-fixtures.swift <folder>
import CoreGraphics
import CoreImage
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let screenshotsFolder = URL(fileURLWithPath: CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : CommandLine.arguments[1] + "/shots")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: screenshotsFolder, withIntermediateDirectories: true)

func photo(width: Int, height: Int) -> CGImage {
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let i = (y * width + x) * 4
            let noise = Int.random(in: 0...50)
            bytes[i] = UInt8(min(255, x * 220 / width + noise))
            bytes[i + 1] = UInt8(min(255, y * 200 / height + noise))
            bytes[i + 2] = UInt8(min(255, 140 + noise))
        }
    }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                   provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
}

func save(_ image: CGImage, _ name: String, _ type: UTType) {
    let dest = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
    precondition(CGImageDestinationFinalize(dest))
}

save(photo(width: 3000, height: 2000), "photo1.jpg", .jpeg)
save(photo(width: 1200, height: 900), "photo2.png", .png)

var box = CGRect(x: 0, y: 0, width: 595, height: 842)
let pdf = CGContext(folder.appendingPathComponent("doc.pdf") as CFURL, mediaBox: &box, nil)!
for page in 1...3 {
    pdf.beginPDFPage(nil)
    pdf.setFillColor(CGColor(red: 0.2 * Double(page), green: 0.4, blue: 0.8, alpha: 1))
    pdf.fill(CGRect(x: 60, y: 60, width: 475, height: 300))
    pdf.endPDFPage()
}
pdf.closePDF()

/// A fake screenshot: white window with text, tagged the way macOS tags real screenshots.
func screenshot(_ lines: [(String, CGFloat, CGFloat)], to url: URL) {
    let width = 1400, height = 900
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for (text, size, top) in lines {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
        ]
        context.textPosition = CGPoint(x: 60, y: CGFloat(height) - top - CTFontGetAscent(font))
        CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes)), context)
    }
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, context.makeImage()!,
                               [kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "Screenshot"]] as CFDictionary)
    precondition(CGImageDestinationFinalize(dest))
}

let report: [(String, CGFloat, CGFloat)] = [
    ("Quarterly Report Q4", 64, 80),
    ("Revenue grew 24 percent compared to last year", 30, 220),
    ("Contact: jane.doe@example.com", 30, 320),
    ("Card: 4242 4242 4242 4242", 30, 400),
]
screenshot(report, to: screenshotsFolder.appendingPathComponent("Screenshot 2026-12-06 at 10.00.00.png"))
screenshot(report, to: folder.appendingPathComponent("receipt.png"))
print("Fixtures written to \(folder.path)")

// A QR code for the "Read QR & Barcodes" check.
let qrFilter = CIFilter(name: "CIQRCodeGenerator")!
qrFilter.setValue(Data("https://onetool.app/test".utf8), forKey: "inputMessage")
let qrImage = qrFilter.outputImage!.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
let qrPadded = qrImage.transformed(by: CGAffineTransform(translationX: 60, y: 60))
    .composited(over: CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: qrImage.extent.insetBy(dx: -60, dy: -60).offsetBy(dx: 60, dy: 60)))
let qrCG = CIContext().createCGImage(qrPadded, from: qrPadded.extent)!
save(qrCG, "qr.png", .png)
