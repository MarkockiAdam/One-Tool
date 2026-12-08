import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum CropMode: Equatable, Sendable {
    case none
    /// Largest centred area with this width:height ratio.
    case aspectRatio(width: Double, height: Double)
    /// Rectangle in 0…1 coordinates of the upright image, origin at the top-left.
    case normalizedRect(CGRect)
}

public struct ImageOptions: Equatable, Sendable {
    /// Output format. `nil` keeps the original format when possible.
    public var format: ImageFormat?
    /// 0…1, used by JPEG and HEIC.
    public var quality: Double
    /// Longest side of the output in pixels. Never upscales.
    public var maxPixelSize: Int?
    /// Scale factor (0…1]. Never upscales.
    public var scale: Double?
    public var crop: CropMode
    /// Keep EXIF/GPS/IPTC data. Off by default for privacy.
    public var preserveMetadata: Bool
    /// When the result is not smaller than the original, delete it and keep the original.
    public var onlyKeepIfSmaller: Bool
    /// Appended to the file name, e.g. "compressed" → photo-compressed.jpg.
    public var outputSuffix: String?

    public init(
        format: ImageFormat? = nil,
        quality: Double = 0.8,
        maxPixelSize: Int? = nil,
        scale: Double? = nil,
        crop: CropMode = .none,
        preserveMetadata: Bool = false,
        onlyKeepIfSmaller: Bool = false,
        outputSuffix: String? = nil
    ) {
        self.format = format
        self.quality = quality
        self.maxPixelSize = maxPixelSize
        self.scale = scale
        self.crop = crop
        self.preserveMetadata = preserveMetadata
        self.onlyKeepIfSmaller = onlyKeepIfSmaller
        self.outputSuffix = outputSuffix
    }
}

public struct ImageResult: Sendable {
    public let input: URL
    /// `nil` when the original was already smaller and was kept.
    public let output: URL?
    public let inputBytes: Int64
    public let outputBytes: Int64
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let format: ImageFormat
}

public enum ImageProcessor {
    public static func process(_ input: URL, options: ImageOptions, outputFolder: URL? = nil) throws -> ImageResult {
        let name = input.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(input as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else {
            throw ToolError.unreadable(name)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard width > 0, height > 0 else { throw ToolError.unreadable(name) }
        let fullLongestSide = max(width, height)

        let sourceFormat = CGImageSourceGetType(source)
            .flatMap { UTType($0 as String) }
            .flatMap { ImageFormat(utType: $0) }

        // 1. Decode upright (EXIF orientation applied). Downscale while decoding when we can: much faster.
        var image: CGImage
        if options.crop == .none {
            let target = targetLongestSide(current: fullLongestSide, options: options) ?? fullLongestSide
            image = try loadUpright(source, maxPixelSize: target, name: name)
        } else {
            image = try loadUpright(source, maxPixelSize: fullLongestSide, name: name)
            let size = CGSize(width: image.width, height: image.height)
            if let rect = cropRect(for: options.crop, imageSize: size), let cropped = image.cropping(to: rect) {
                image = cropped
            }
            let longest = max(image.width, image.height)
            if let target = targetLongestSide(current: longest, options: options), target < longest {
                image = try resized(image, longestSide: target, name: name)
            }
        }

        // 2. Pick the output format.
        let format = resolveFormat(requested: options.format, source: sourceFormat, hasAlpha: hasAlpha(image))
        if hasAlpha(image) && !format.supportsTransparency {
            image = try redraw(image, width: image.width, height: image.height, flattenOnWhite: true, name: name)
        }

        // 3. Write.
        let suffix = options.outputSuffix ?? (format == sourceFormat ? "edited" : nil)
        let output = OutputNaming.outputURL(for: input, suffix: suffix, pathExtension: format.fileExtension, in: outputFolder)
        let metadata = options.preserveMetadata ? preservedMetadata(from: properties) : [:]
        try write(image, to: output, format: format, quality: options.quality, metadata: metadata)

        let inputBytes = FileInfo.size(of: input)
        let outputBytes = FileInfo.size(of: output)
        if options.onlyKeepIfSmaller && outputBytes >= inputBytes {
            try? FileManager.default.removeItem(at: output)
            return ImageResult(input: input, output: nil, inputBytes: inputBytes, outputBytes: inputBytes,
                               pixelWidth: width, pixelHeight: height, format: sourceFormat ?? format)
        }
        return ImageResult(input: input, output: output, inputBytes: inputBytes, outputBytes: outputBytes,
                           pixelWidth: image.width, pixelHeight: image.height, format: format)
    }

    /// Upright preview for the UI (crop editor, thumbnails).
    public static func previewImage(at url: URL, maxPixelSize: Int = 1600) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return try? loadUpright(source, maxPixelSize: maxPixelSize, name: url.lastPathComponent)
    }

    /// Pixel size of the image as it appears upright.
    public static func uprightPixelSize(of url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue else { return nil }
        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        return (5...8).contains(orientation) ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
    }

    // MARK: - Geometry (pure, unit-tested)

    public static func targetLongestSide(current: Int, options: ImageOptions) -> Int? {
        var candidates: [Int] = []
        if let max = options.maxPixelSize, max > 0 { candidates.append(max) }
        if let scale = options.scale, scale > 0 { candidates.append(Int((Double(current) * scale).rounded())) }
        guard let target = candidates.min() else { return nil }
        return min(max(target, 1), current)
    }

    /// Pixel rect (top-left origin) for a crop mode, or nil when nothing should be cropped.
    public static func cropRect(for mode: CropMode, imageSize: CGSize) -> CGRect? {
        let w = imageSize.width, h = imageSize.height
        guard w > 0, h > 0 else { return nil }
        switch mode {
        case .none:
            return nil
        case let .aspectRatio(aw, ah):
            guard aw > 0, ah > 0 else { return nil }
            let target = aw / ah
            if w / h > target {
                let newWidth = max(1, (h * target).rounded())
                return CGRect(x: ((w - newWidth) / 2).rounded(.down), y: 0, width: newWidth, height: h)
            } else {
                let newHeight = max(1, (w / target).rounded())
                return CGRect(x: 0, y: ((h - newHeight) / 2).rounded(.down), width: w, height: newHeight)
            }
        case .normalizedRect(let rect):
            let clamped = rect.standardized.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !clamped.isNull, clamped.width > 0, clamped.height > 0 else { return nil }
            let x = (clamped.minX * w).rounded()
            let y = (clamped.minY * h).rounded()
            let cw = max(1, min(w - x, (clamped.width * w).rounded()))
            let ch = max(1, min(h - y, (clamped.height * h).rounded()))
            return CGRect(x: x, y: y, width: cw, height: ch)
        }
    }

    // MARK: - Building blocks (also used by the PDF tools)

    static func loadUpright(_ source: CGImageSource, maxPixelSize: Int, name: String) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelSize),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ToolError.unreadable(name)
        }
        return image
    }

    static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }

    static func resized(_ image: CGImage, longestSide: Int, name: String) throws -> CGImage {
        let scale = Double(longestSide) / Double(max(image.width, image.height))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        return try redraw(image, width: width, height: height, flattenOnWhite: false, name: name)
    }

    static func redraw(_ image: CGImage, width: Int, height: Int, flattenOnWhite: Bool, name: String) throws -> CGImage {
        let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
        let preferred = (image.colorSpace?.model == .rgb) ? image.colorSpace! : sRGB
        let alphaInfo: CGImageAlphaInfo = flattenOnWhite ? .noneSkipLast : .premultipliedLast
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        for space in [preferred, sRGB] {
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: space, bitmapInfo: alphaInfo.rawValue) else { continue }
            context.interpolationQuality = .high
            if flattenOnWhite {
                context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
                context.fill(rect)
            }
            context.draw(image, in: rect)
            if let result = context.makeImage() { return result }
        }
        throw ToolError.unreadable(name)
    }

    static func resolveFormat(requested: ImageFormat?, source: ImageFormat?, hasAlpha: Bool) -> ImageFormat {
        let writable = ImageFormat.writable
        if let requested, writable.contains(requested) { return requested }
        if requested == nil, let source, writable.contains(source) { return source }
        return hasAlpha ? .png : .jpeg
    }

    static func preservedMetadata(from properties: [CFString: Any]) -> [CFString: Any] {
        var metadata: [CFString: Any] = [:]
        for key in [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary] {
            if let value = properties[key] { metadata[key] = value }
        }
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            metadata[kCGImagePropertyTIFFDictionary] = tiff
        }
        return metadata
    }

    static func write(_ image: CGImage, to url: URL, format: ImageFormat, quality: Double, metadata: [CFString: Any]) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, format.utType.identifier as CFString, 1, nil) else {
            throw ToolError.unsupported("This Mac can’t save \(format.displayName) images.")
        }
        var properties = metadata
        properties[kCGImagePropertyOrientation] = 1 // pixels are already upright
        if format.isLossy {
            properties[kCGImageDestinationLossyCompressionQuality] = min(max(quality, 0), 1)
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: url)
            throw ToolError.writeFailed(url.lastPathComponent)
        }
    }

    static func jpegData(_ image: CGImage, quality: Double) throws -> Data {
        try encode(image, format: .jpeg, quality: quality)
    }

    /// Encodes in memory (no metadata), e.g. to measure the size a setting would produce.
    static func encode(_ image: CGImage, format: ImageFormat, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.utType.identifier as CFString, 1, nil) else {
            throw ToolError.unsupported("This Mac can’t save \(format.displayName) images.")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ToolError.unsupported("\(format.displayName) encoding failed.") }
        return data as Data
    }
}
