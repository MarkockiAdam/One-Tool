import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

public enum WiFiSecurity: String, CaseIterable, Identifiable, Sendable {
    case wpa = "WPA", wep = "WEP", none = "nopass"
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .wpa: return "WPA / WPA2 / WPA3"
        case .wep: return "WEP (old)"
        case .none: return "No password"
        }
    }
}

/// One code found in an image.
public struct ScannedCode: Sendable, Equatable {
    public let payload: String
    /// "QR", "EAN-13", "Code 128", …
    public let kind: String
}

/// Make and read QR codes, entirely on the Mac.
public enum QRCode {
    /// Text a phone camera reads as "join this Wi-Fi network".
    public static func wifiPayload(ssid: String, password: String, security: WiFiSecurity, hidden: Bool = false) -> String {
        func escape(_ value: String) -> String {
            var result = ""
            for character in value {
                if "\\;,:\"".contains(character) { result.append("\\") }
                result.append(character)
            }
            return result
        }
        var payload = "WIFI:T:\(security.rawValue);S:\(escape(ssid));"
        if security != .none { payload += "P:\(escape(password));" }
        if hidden { payload += "H:true;" }
        return payload + ";"
    }

    /// A crisp black-on-white QR code about `size` pixels wide (including the white border scanners need).
    public static func image(for text: String, size: Int = 1024) throws -> CGImage {
        guard !text.isEmpty else { throw ToolError.invalidInput("Type something to put in the QR code.") }
        let data = Data(text.utf8)
        guard data.count <= 2_000 else {
            throw ToolError.invalidInput("That’s too much text for one QR code. Keep it under about 2,000 characters.")
        }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let code = filter.outputImage else { throw ToolError.unsupported("Couldn’t make a QR code from that text.") }

        let quietZone: CGFloat = 4 // modules of white around the code
        let modules = code.extent.width
        let scale = max(1, (CGFloat(size) / (modules + quietZone * 2)).rounded(.down))
        let scaled = code.samplingNearest().transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let side = (modules + quietZone * 2) * scale
        let canvas = CGRect(x: 0, y: 0, width: side, height: side)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: canvas)
        let placed = scaled.transformed(by: CGAffineTransform(translationX: quietZone * scale, y: quietZone * scale))
        let composed = placed.composited(over: white)

        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let image = context.createCGImage(composed, from: canvas, format: .RGBA8,
                                                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else {
            throw ToolError.unsupported("Couldn’t draw the QR code.")
        }
        return image
    }

    /// Saves the QR code as a PNG.
    public static func write(_ text: String, to url: URL, size: Int = 1024) throws {
        let code = try QRCode.image(for: text, size: size)
        try ImageProcessor.write(code, to: url, format: .png, quality: 1, metadata: [:])
    }

    /// Every QR code and barcode found in an image file.
    public static func read(_ url: URL) throws -> [ScannedCode] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ToolError.unreadable(url.lastPathComponent)
        }
        return try read(image)
    }

    public static func read(_ image: CGImage) throws -> [ScannedCode] {
        let request = VNDetectBarcodesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw ToolError.externalToolFailed(tool: "Code reader", message: error.localizedDescription)
        }
        var seen = Set<String>()
        var codes: [ScannedCode] = []
        for observation in request.results ?? [] {
            guard let payload = observation.payloadStringValue, !payload.isEmpty, !seen.contains(payload) else { continue }
            seen.insert(payload)
            codes.append(ScannedCode(payload: payload, kind: kindName(observation.symbology)))
        }
        return codes
    }

    static func kindName(_ symbology: VNBarcodeSymbology) -> String {
        switch symbology {
        case .qr: return "QR"
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .upce: return "UPC-E"
        case .code128: return "Code 128"
        case .code39: return "Code 39"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .dataMatrix: return "Data Matrix"
        default: return "Barcode"
        }
    }
}
