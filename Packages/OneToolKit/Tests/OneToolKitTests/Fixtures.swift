import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import XCTest

/// Generates test files on the fly so the repository holds no binary fixtures.
enum Fixtures {
    static func makeTempFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("OneToolTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A noisy gradient image (noise makes compression results realistic). Red block marks the top-left corner.
    static func makeImage(width: Int, height: Int, alpha: Bool = false) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: (alpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)!
        if alpha { context.clear(CGRect(x: 0, y: 0, width: width, height: height)) }
        var generator = SystemRandomNumberGenerator()
        let step = max(1, min(width, height) / 64)
        for y in stride(from: 0, to: height, by: step) {
            for x in stride(from: 0, to: width, by: step) {
                let noise = Double.random(in: 0...0.25, using: &generator)
                context.setFillColor(CGColor(red: Double(x) / Double(width), green: Double(y) / Double(height),
                                             blue: 0.5 + noise, alpha: alpha && x < width / 2 ? 0.4 : 1))
                context.fill(CGRect(x: x, y: y, width: step, height: step))
            }
        }
        // CoreGraphics origin is bottom-left, so this is the visual top-left corner.
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: height - height / 4, width: width / 4, height: height / 4))
        return context.makeImage()!
    }

    /// Photo-like pixels: smooth gradient plus per-pixel sensor noise (doesn't compress losslessly, like real photos).
    static func makePhoto(width: Int, height: Int) -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        var generator = SystemRandomNumberGenerator()
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let noise = Int(UInt8.random(in: 0...60, using: &generator))
                bytes[i] = UInt8(min(255, x * 200 / width + noise))
                bytes[i + 1] = UInt8(min(255, y * 200 / height + noise))
                bytes[i + 2] = UInt8(min(255, 120 + noise))
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }

    @discardableResult
    static func writeImage(_ image: CGImage, to url: URL, type: UTType, orientation: Int = 1, quality: Double = 1.0,
                           exif: Bool = false) -> URL {
        let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        var properties: [CFString: Any] = [kCGImagePropertyOrientation: orientation,
                                           kCGImageDestinationLossyCompressionQuality: quality]
        if exif {
            properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifUserComment: "secret"]
            properties[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 50.06, kCGImagePropertyGPSLatitudeRef: "N"]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        return url
    }

    static func pixelSize(of url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return nil }
        let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        return CGSize(width: w, height: h)
    }

    static func properties(of url: URL) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [:] }
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
    }

    static func typeIdentifier(of url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceGetType(source) as String?
    }

    /// RGBA of one pixel (x, y from the top-left).
    static func pixel(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        var data = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Int(data[0]), Int(data[1]), Int(data[2]))
    }

    static func loadImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// A PDF whose pages say their number; optionally with a big photo on every page.
    @discardableResult
    static func writePDF(to url: URL, pages: Int, withPhoto: Bool = false, size: CGSize = CGSize(width: 595, height: 842)) -> URL {
        var box = CGRect(origin: .zero, size: size)
        let context = CGContext(url as CFURL, mediaBox: &box, nil)!
        let photo = withPhoto ? makePhoto(width: 2400, height: 1800) : nil
        for index in 1...pages {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray: Double(index % 5) / 5, alpha: 1))
            context.fill(CGRect(x: 40, y: 40, width: 100, height: 100))
            if let photo { context.draw(photo, in: CGRect(x: 40, y: 200, width: 515, height: 386)) }
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    /// A short silent H.264 video, or nil if this machine can't encode video (some CI VMs).
    static func writeVideo(to url: URL, seconds: Int = 1, withAudio: Bool = false) async -> URL? {
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return nil }
        let width = 640, height = 480
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        guard writer.startWriting() else { return nil }
        writer.startSession(atSourceTime: .zero)
        let fps: Int32 = 30
        for frame in 0..<(Int(fps) * seconds) {
            while !input.isReadyForMoreMediaData { try? await Task.sleep(nanoseconds: 5_000_000) }
            guard let pool = adaptor.pixelBufferPool else { return nil }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { return nil }
            CVPixelBufferLockBaseAddress(buffer, [])
            let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
            let count = CVPixelBufferGetBytesPerRow(buffer) * height
            for i in 0..<count { base[i] = UInt8((i + frame * 7) % 255) }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps)) else { return nil }
        }
        input.markAsFinished()
        await writer.finishWriting()
        return writer.status == .completed ? url : nil
    }
}
