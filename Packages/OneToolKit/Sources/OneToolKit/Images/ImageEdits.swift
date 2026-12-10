import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Shared steps: open a photo the right way up, and save a result in the same kind of file.
enum ImageFile {
    static func loadUpright(_ input: URL) throws -> (image: CGImage, source: CGImageSource) {
        let name = input.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let size = ImageProcessor.uprightPixelSize(of: input) else { throw ToolError.unreadable(name) }
        let image = try ImageProcessor.loadUpright(source, maxPixelSize: Int(max(size.width, size.height)), name: name)
        return (image, source)
    }

    /// Saves next to the original with `suffix`, in the original's format when this Mac can write it.
    /// Camera info is kept, but the location never is.
    static func save(_ image: CGImage, from input: URL, source: CGImageSource, suffix: String, outputFolder: URL?) throws -> URL {
        let sourceFormat = CGImageSourceGetType(source).flatMap { UTType($0 as String) }.flatMap(ImageFormat.init(utType:))
        let format = ImageProcessor.resolveFormat(requested: nil, source: sourceFormat, hasAlpha: ImageProcessor.hasAlpha(image))
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var metadata = ImageProcessor.preservedMetadata(from: props)
        metadata[kCGImagePropertyGPSDictionary] = nil
        let output = OutputNaming.outputURL(for: input, suffix: suffix, pathExtension: format.fileExtension, in: outputFolder)
        try ImageProcessor.write(image, to: output, format: format, quality: 0.92, metadata: metadata)
        return output
    }

    static func context(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

// MARK: - Rotate and flip

public enum ImageTurn: String, CaseIterable, Identifiable, Sendable {
    case left, right, upsideDown, flipSideways, flipUpsideDown
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .left: return "Turn left"
        case .right: return "Turn right"
        case .upsideDown: return "Turn around"
        case .flipSideways: return "Mirror"
        case .flipUpsideDown: return "Flip upside down"
        }
    }
}

public enum ImageRotator {
    public static func render(_ image: CGImage, turn: ImageTurn) -> CGImage? {
        let w = image.width, h = image.height
        let swaps = turn == .left || turn == .right
        guard let context = ImageFile.context(width: swaps ? h : w, height: swaps ? w : h) else { return nil }
        let W = CGFloat(w), H = CGFloat(h)
        switch turn {
        case .left: context.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: H, ty: 0))
        case .right: context.concatenate(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: W))
        case .upsideDown: context.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: W, ty: H))
        case .flipSideways: context.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: W, ty: 0))
        case .flipUpsideDown: context.concatenate(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: H))
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: W, height: H))
        return context.makeImage()
    }

    public static func rotate(_ input: URL, turn: ImageTurn, outputFolder: URL? = nil) throws -> URL {
        let (image, source) = try ImageFile.loadUpright(input)
        guard let turned = render(image, turn: turn) else { throw ToolError.writeFailed(input.lastPathComponent) }
        return try ImageFile.save(turned, from: input, source: source, suffix: "rotated", outputFolder: outputFolder)
    }
}

// MARK: - Blur faces

public enum FaceBlurrer {
    /// Face boxes in pixels (bottom-left origin), a little bigger than the face so hair and chin are covered too.
    public static func faces(in image: CGImage) throws -> [CGRect] {
        let request = VNDetectFaceRectanglesRequest()
        try VNImageRequestHandler(cgImage: image).perform([request])
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        return (request.results ?? []).map { face in
            let box = VNImageRectForNormalizedRect(face.boundingBox, image.width, image.height)
            return box.insetBy(dx: -box.width * 0.2, dy: -box.height * 0.25).intersection(bounds).integral
        }
    }

    /// Saves a copy with every face pixelated. Returns the new file and how many faces were hidden.
    public static func blurFaces(_ input: URL, outputFolder: URL? = nil) throws -> (output: URL, faces: Int) {
        let name = input.lastPathComponent
        let (image, source) = try ImageFile.loadUpright(input)
        let boxes = try faces(in: image)
        guard !boxes.isEmpty else { throw ToolError.invalidInput("No faces found in “\(name)”.") }
        guard let context = ImageFile.context(width: image.width, height: image.height) else { throw ToolError.writeFailed(name) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        for box in boxes {
            AnnotationRenderer.redact(context: context, source: image, rect: box, style: .pixelate)
        }
        guard let result = context.makeImage() else { throw ToolError.writeFailed(name) }
        let output = try ImageFile.save(result, from: input, source: source, suffix: "faces-hidden", outputFolder: outputFolder)
        return (output, boxes.count)
    }
}

// MARK: - Watermark

public enum WatermarkPlace: String, CaseIterable, Identifiable, Sendable {
    case bottomRight, bottomLeft, center, tiled
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .bottomRight: return "Bottom right"
        case .bottomLeft: return "Bottom left"
        case .center: return "Middle"
        case .tiled: return "All over"
        }
    }
}

public enum ImageWatermarker {
    /// Draws white text with a soft dark edge, so it shows on light and dark photos.
    public static func render(_ image: CGImage, text: String, place: WatermarkPlace, opacity: Double) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        guard let context = ImageFile.context(width: image.width, height: image.height) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let short = min(w, h)
        let fontSize = max(12, short * (place == .tiled ? 0.05 : 0.045))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let alpha = min(max(opacity, 0.05), 1)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 1, green: 1, blue: 1, alpha: alpha),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let bounds = CTLineGetImageBounds(line, context)
        let margin = short * 0.03

        context.setShadow(offset: .zero, blur: fontSize * 0.25, color: CGColor(red: 0, green: 0, blue: 0, alpha: alpha * 0.6))
        func draw(at point: CGPoint) {
            context.textPosition = CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
            CTLineDraw(line, context)
        }
        switch place {
        case .bottomRight: draw(at: CGPoint(x: w - margin - bounds.width, y: margin))
        case .bottomLeft: draw(at: CGPoint(x: margin, y: margin))
        case .center: draw(at: CGPoint(x: (w - bounds.width) / 2, y: (h - bounds.height) / 2))
        case .tiled:
            context.translateBy(x: w / 2, y: h / 2)
            context.rotate(by: .pi / 6)
            let stepX = bounds.width + fontSize * 3, stepY = fontSize * 4
            let reach = sqrt(w * w + h * h) / 2
            var y = -reach, row = 0
            while y < reach {
                var x = -reach + (row.isMultiple(of: 2) ? 0 : stepX / 2)
                while x < reach { draw(at: CGPoint(x: x, y: y)); x += stepX }
                y += stepY; row += 1
            }
        }
        return context.makeImage()
    }

    public static func watermark(_ input: URL, text: String, place: WatermarkPlace, opacity: Double,
                                 outputFolder: URL? = nil) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ToolError.invalidInput("Type the words to put on the image.") }
        let (image, source) = try ImageFile.loadUpright(input)
        guard let marked = render(image, text: trimmed, place: place, opacity: opacity) else {
            throw ToolError.writeFailed(input.lastPathComponent)
        }
        return try ImageFile.save(marked, from: input, source: source, suffix: "watermarked", outputFolder: outputFolder)
    }
}

// MARK: - Images to GIF

public enum GIFMaker {
    /// Plays the images in order as a looping GIF. Each picture is fitted onto a canvas the shape of the first one.
    public static func makeGIF(_ inputs: [URL], secondsPerImage: Double, maxSize: Int, to output: URL) throws {
        guard inputs.count >= 2 else { throw ToolError.invalidInput("Add at least two images to make a GIF.") }
        let first = try ImageFile.loadUpright(inputs[0]).image
        let scale = min(1, Double(maxSize) / Double(max(first.width, first.height)))
        let width = max(1, Int((Double(first.width) * scale).rounded()))
        let height = max(1, Int((Double(first.height) * scale).rounded()))

        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.gif.identifier as CFString, inputs.count, nil) else {
            throw ToolError.unsupported("This Mac can’t save GIF images.")
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let delay = min(max(secondsPerImage, 0.05), 10)
        let frameProperties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay,
                                                               kCGImagePropertyGIFUnclampedDelayTime: delay]] as CFDictionary
        for url in inputs {
            let image = try ImageFile.loadUpright(url).image
            guard let context = ImageFile.context(width: width, height: height) else { throw ToolError.writeFailed(output.lastPathComponent) }
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.interpolationQuality = .high
            let fit = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
            let w = Double(image.width) * fit, h = Double(image.height) * fit
            context.draw(image, in: CGRect(x: (Double(width) - w) / 2, y: (Double(height) - h) / 2, width: w, height: h))
            guard let frame = context.makeImage() else { throw ToolError.writeFailed(output.lastPathComponent) }
            CGImageDestinationAddImage(destination, frame, frameProperties)
        }
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: output)
            throw ToolError.writeFailed(output.lastPathComponent)
        }
    }
}
