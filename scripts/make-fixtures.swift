// Creates sample files for the UI smoke test: swift scripts/make-fixtures.swift <folder>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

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
print("Fixtures written to \(folder.path)")
