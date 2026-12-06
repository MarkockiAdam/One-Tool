import AppKit
import CoreGraphics
import CoreImage
import CoreText
import Foundation

public struct RGBAColor: Equatable, Hashable, Sendable {
    public var red: Double, green: Double, blue: Double, alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    public var cgColor: CGColor { CGColor(red: red, green: green, blue: blue, alpha: alpha) }

    public static let red = RGBAColor(red: 0.96, green: 0.23, blue: 0.21)
    public static let yellow = RGBAColor(red: 1.0, green: 0.83, blue: 0.0)
    public static let blue = RGBAColor(red: 0.0, green: 0.48, blue: 1.0)
    public static let green = RGBAColor(red: 0.2, green: 0.78, blue: 0.35)
    public static let black = RGBAColor(red: 0, green: 0, blue: 0)
    public static let white = RGBAColor(red: 1, green: 1, blue: 1)
}

public enum RedactionStyle: String, CaseIterable, Identifiable, Sendable {
    case block, pixelate
    public var id: String { rawValue }
    public var displayName: String { self == .block ? "Black box" : "Pixelate" }
}

/// A mark drawn on top of an image. Points are normalized (0…1), origin top-left.
public struct Annotation: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case rectangle
        case arrow
        case highlight
        case text(String)
        case redact(RedactionStyle)
    }

    public var id = UUID()
    public var kind: Kind
    public var start: CGPoint
    public var end: CGPoint
    public var color: RGBAColor

    public init(kind: Kind, start: CGPoint, end: CGPoint, color: RGBAColor = .red) {
        self.kind = kind
        self.start = start
        self.end = end
        self.color = color
    }

    /// The rectangle spanned by start and end.
    public var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }
}

/// Burns annotations and redactions into an image.
public enum AnnotationRenderer {
    public static func render(_ image: CGImage, annotations: [Annotation]) -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let size = CGSize(width: width, height: height)
        context.draw(image, in: CGRect(origin: .zero, size: size))
        let stroke = max(3, min(size.width, size.height) * 0.005)

        // Redactions first, so marks drawn on top stay visible.
        for annotation in annotations {
            if case .redact(let style) = annotation.kind {
                redact(context: context, source: image, rect: pixelRect(annotation.rect, size: size), style: style)
            }
        }
        for annotation in annotations {
            let rect = pixelRect(annotation.rect, size: size)
            switch annotation.kind {
            case .redact:
                continue
            case .rectangle:
                context.setStrokeColor(annotation.color.cgColor)
                context.setLineWidth(stroke)
                context.stroke(rect.insetBy(dx: stroke / 2, dy: stroke / 2))
            case .highlight:
                context.saveGState()
                context.setBlendMode(.multiply)
                context.setFillColor(RGBAColor(red: annotation.color.red, green: annotation.color.green,
                                               blue: annotation.color.blue, alpha: 0.45).cgColor)
                context.fill(rect)
                context.restoreGState()
            case .arrow:
                drawArrow(context: context, from: pixelPoint(annotation.start, size: size),
                          to: pixelPoint(annotation.end, size: size), width: stroke, color: annotation.color.cgColor)
            case .text(let string):
                drawText(string, context: context, at: pixelPoint(annotation.start, size: size),
                         fontSize: max(16, size.height * 0.035), color: annotation.color)
            }
        }
        return context.makeImage()
    }

    /// Saves a marked-up copy next to the original (or in `outputFolder`).
    public static func export(_ input: URL, annotations: [Annotation], suffix: String = "markup", outputFolder: URL? = nil) throws -> URL {
        let image = try TextRecognizer.loadImage(input)
        guard let rendered = render(image, annotations: annotations) else { throw ToolError.writeFailed(input.lastPathComponent) }
        let format: ImageFormat = input.pathExtension.lowercased() == "jpg" || input.pathExtension.lowercased() == "jpeg" ? .jpeg : .png
        let output = OutputNaming.outputURL(for: input, suffix: suffix, pathExtension: format.fileExtension, in: outputFolder)
        try ImageProcessor.write(rendered, to: output, format: format, quality: 0.92, metadata: [:])
        return output
    }

    // MARK: Drawing helpers (CoreGraphics has a bottom-left origin)

    static func pixelRect(_ normalized: CGRect, size: CGSize) -> CGRect {
        CGRect(x: normalized.minX * size.width, y: (1 - normalized.maxY) * size.height,
               width: normalized.width * size.width, height: normalized.height * size.height).integral
    }

    static func pixelPoint(_ normalized: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: normalized.x * size.width, y: (1 - normalized.y) * size.height)
    }

    static func redact(context: CGContext, source: CGImage, rect: CGRect, style: RedactionStyle) {
        let padded = rect.insetBy(dx: -2, dy: -2).intersection(CGRect(x: 0, y: 0, width: source.width, height: source.height))
        guard !padded.isNull, padded.width > 0, padded.height > 0 else { return }
        switch style {
        case .block:
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            context.fill(padded)
        case .pixelate:
            let ciImage = CIImage(cgImage: source)
            let block = max(8, min(padded.width, padded.height) / 3)
            guard let filter = CIFilter(name: "CIPixellate") else { return }
            filter.setValue(ciImage.clampedToExtent(), forKey: kCIInputImageKey)
            filter.setValue(block, forKey: kCIInputScaleKey)
            filter.setValue(CIVector(x: padded.midX, y: padded.midY), forKey: kCIInputCenterKey)
            guard let output = filter.outputImage,
                  let pixels = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: padded) else {
                context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
                context.fill(padded)
                return
            }
            context.draw(pixels, in: padded)
        }
    }

    static func drawArrow(context: CGContext, from start: CGPoint, to end: CGPoint, width: CGFloat, color: CGColor) {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = sqrt(dx * dx + dy * dy)
        guard length > 1 else { return }
        let headLength = min(length * 0.4, max(18, width * 6))
        let angle = atan2(dy, dx)
        let base = CGPoint(x: end.x - cos(angle) * headLength * 0.8, y: end.y - sin(angle) * headLength * 0.8)
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.move(to: start)
        context.addLine(to: base)
        context.strokePath()
        let spread = CGFloat.pi / 7
        context.move(to: end)
        context.addLine(to: CGPoint(x: end.x - cos(angle - spread) * headLength, y: end.y - sin(angle - spread) * headLength))
        context.addLine(to: CGPoint(x: end.x - cos(angle + spread) * headLength, y: end.y - sin(angle + spread) * headLength))
        context.closePath()
        context.fillPath()
    }

    static func drawText(_ string: String, context: CGContext, at topLeft: CGPoint, fontSize: CGFloat, color: RGBAColor) {
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        let ascent = CTFontGetAscent(font)
        context.saveGState()
        // A soft white outline keeps text readable on any background.
        context.setShadow(offset: .zero, blur: fontSize * 0.25, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
        context.textPosition = CGPoint(x: topLeft.x, y: topLeft.y - ascent)
        CTLineDraw(line, context)
        context.restoreGState()
    }
}
