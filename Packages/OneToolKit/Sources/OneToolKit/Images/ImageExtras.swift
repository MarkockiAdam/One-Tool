import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

// MARK: - Remove background

public enum BackgroundRemover {
    /// Cuts the main subject (people, pets, objects) out of a photo and saves it as a see-through PNG.
    /// Uses Apple's on-device subject lift, the same as long-pressing a photo in Photos.
    public static func removeBackground(_ input: URL, outputFolder: URL? = nil) throws -> URL {
        let name = input.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let size = ImageProcessor.uprightPixelSize(of: input) else { throw ToolError.unreadable(name) }
        let image = try ImageProcessor.loadUpright(source, maxPixelSize: Int(max(size.width, size.height)), name: name)

        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        do {
            try handler.perform([request])
        } catch {
            throw ToolError.unsupported("This Mac can’t cut out backgrounds. It needs macOS 14 on a Mac that supports it.")
        }
        guard let result = request.results?.first, !result.allInstances.isEmpty else {
            throw ToolError.invalidInput("Couldn’t find a person or object to cut out in “\(name)”.")
        }
        let masked = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler, croppedToInstancesExtent: false)
        let ciImage = CIImage(cvPixelBuffer: masked)
        guard let cutOut = CIContext().createCGImage(ciImage, from: ciImage.extent) else { throw ToolError.writeFailed(name) }

        let output = OutputNaming.outputURL(for: input, suffix: "no-background", pathExtension: "png", in: outputFolder)
        try ImageProcessor.write(cutOut, to: output, format: .png, quality: 1, metadata: [:])
        return output
    }
}

// MARK: - Remove location and photo info

public enum PhotoInfoRemover {
    public enum Mode: String, CaseIterable, Identifiable, Sendable {
        case everything, locationOnly
        public var id: String { rawValue }
        public var title: String { self == .everything ? "All photo info" : "Only the location" }
    }

    /// The kinds of hidden info a photo carries, in plain words, e.g. ["location", "camera", "date taken"].
    public static func info(in url: URL) -> [String] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return [] }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        var found: [String] = []
        if props[kCGImagePropertyGPSDictionary] != nil { found.append("location") }
        if tiff[kCGImagePropertyTIFFMake] != nil || tiff[kCGImagePropertyTIFFModel] != nil { found.append("camera") }
        if exif[kCGImagePropertyExifDateTimeOriginal] != nil || tiff[kCGImagePropertyTIFFDateTime] != nil { found.append("date taken") }
        if found.isEmpty, !exif.isEmpty || props[kCGImagePropertyIPTCDictionary] != nil { found.append("other info") }
        return found
    }

    /// Saves a copy without the hidden info. The pixels are copied as they are, so there is no quality loss.
    public static func clean(_ input: URL, mode: Mode = .everything, outputFolder: URL? = nil) throws -> URL {
        let name = input.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let type = CGImageSourceGetType(source),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            throw ToolError.unreadable(name)
        }
        let output = OutputNaming.outputURL(for: input, suffix: "clean", in: outputFolder)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type, 1, nil) else {
            throw ToolError.unsupported("One Tool can’t save this kind of image.")
        }
        var options: [CFString: Any] = [kCGImageMetadataShouldExcludeGPS: true]
        if mode == .everything {
            // Replace all metadata with only which way up the photo is.
            let metadata = CGImageMetadataCreateMutable()
            let orientation = props[kCGImagePropertyOrientation] as? NSNumber ?? 1
            CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary,
                                                         kCGImagePropertyTIFFOrientation, orientation)
            options[kCGImageDestinationMetadata] = metadata
            options[kCGImageDestinationMergeMetadata] = false
        }
        var error: Unmanaged<CFError>?
        guard CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, &error) else {
            try? FileManager.default.removeItem(at: output)
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        return output
    }
}

// MARK: - Screenshot background

public struct FrameStyle: Equatable, Sendable {
    /// Background colours, top-left to bottom-right. The same colour twice is a solid background.
    public var start: RGBAColor
    public var end: RGBAColor
    /// Space around the screenshot, as a share of its longer side.
    public var padding: Double
    public var roundCorners: Bool
    public var shadow: Bool

    public init(start: RGBAColor, end: RGBAColor, padding: Double = 0.08, roundCorners: Bool = true, shadow: Bool = true) {
        self.start = start
        self.end = end
        self.padding = padding
        self.roundCorners = roundCorners
        self.shadow = shadow
    }
}

public enum ScreenshotFramer {
    /// Draws the screenshot on a background, ready to post.
    public static func render(_ image: CGImage, style: FrameStyle) -> CGImage? {
        let width = Double(image.width), height = Double(image.height)
        let pad = (max(width, height) * style.padding).rounded()
        let canvas = CGSize(width: width + pad * 2, height: height + pad * 2)
        guard let context = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [style.start.cgColor, style.end.cgColor] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: canvas.height), end: CGPoint(x: canvas.width, y: 0), options: [])

        let rect = CGRect(x: pad, y: pad, width: width, height: height)
        let radius = style.roundCorners ? (min(width, height) * 0.025).rounded() : 0
        let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if style.shadow {
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -pad * 0.15), blur: pad * 0.5,
                              color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
            context.addPath(shape)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fillPath()
            context.restoreGState()
        }
        context.addPath(shape)
        context.clip()
        context.draw(image, in: rect)
        return context.makeImage()
    }

    public static func frame(_ input: URL, style: FrameStyle, outputFolder: URL? = nil) throws -> URL {
        let name = input.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let size = ImageProcessor.uprightPixelSize(of: input) else { throw ToolError.unreadable(name) }
        let image = try ImageProcessor.loadUpright(source, maxPixelSize: Int(max(size.width, size.height)), name: name)
        guard let framed = render(image, style: style) else { throw ToolError.writeFailed(name) }
        let output = OutputNaming.outputURL(for: input, suffix: "framed", pathExtension: "png", in: outputFolder)
        try ImageProcessor.write(framed, to: output, format: .png, quality: 1, metadata: [:])
        return output
    }
}
