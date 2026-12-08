import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// A common upload limit people actually hit (1 KB = 1,000 bytes, like Finder).
public struct SizeTarget: Identifiable, Hashable, Sendable {
    public let label: String
    public let bytes: Int64
    public var id: Int64 { bytes }

    public init(label: String, bytes: Int64) {
        self.label = label
        self.bytes = bytes
    }

    public static let presets: [SizeTarget] = [
        SizeTarget(label: "100 KB", bytes: 100_000),
        SizeTarget(label: "500 KB", bytes: 500_000),
        SizeTarget(label: "1 MB", bytes: 1_000_000),
        SizeTarget(label: "2 MB", bytes: 2_000_000),
        SizeTarget(label: "5 MB", bytes: 5_000_000),
        SizeTarget(label: "10 MB — Moodle, Canvas", bytes: 10_000_000),
        SizeTarget(label: "25 MB — Gmail", bytes: 25_000_000),
    ]
}

public struct FitResult: Sendable {
    public let input: URL
    public let output: URL
    public let inputBytes: Int64
    public let outputBytes: Int64
    /// False when even the smallest setting was still over the target (the smallest result is kept).
    public let metTarget: Bool
}

/// "Make this file smaller than X": tries settings from best quality down until the file fits.
public enum SizeFitter {
    public enum Kind: Sendable { case image, pdf, video }

    public static func kind(of url: URL) -> Kind? {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return nil }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || MediaTools.videoExtensions.contains(url.pathExtension.lowercased()) { return .video }
        return nil
    }

    public static func fit(_ input: URL, maxBytes: Int64, outputFolder: URL? = nil,
                           progress: ((Double) -> Void)? = nil) async throws -> FitResult {
        guard maxBytes > 0 else { throw ToolError.invalidInput("Choose a size bigger than zero.") }
        switch kind(of: input) {
        case .image: return try fitImage(input, maxBytes: maxBytes, outputFolder: outputFolder)
        case .pdf: return try fitPDF(input, maxBytes: maxBytes, outputFolder: outputFolder)
        case .video: return try await fitVideo(input, maxBytes: maxBytes, outputFolder: outputFolder, progress: progress)
        case nil: throw ToolError.unsupported("“\(input.lastPathComponent)” isn’t an image, PDF or video.")
        }
    }

    // MARK: Images

    /// Keeps the largest pixel size it can, and the highest quality at that size, that fits under `maxBytes`.
    public static func fitImage(_ input: URL, maxBytes: Int64, outputFolder: URL? = nil) throws -> FitResult {
        let name = input.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let size = ImageProcessor.uprightPixelSize(of: input) else { throw ToolError.unreadable(name) }
        let fullLongest = Int(max(size.width, size.height))
        let inputBytes = FileInfo.size(of: input)
        // Already a JPEG under the limit: keep it as it is rather than re-encoding it.
        if inputBytes <= maxBytes, ["jpg", "jpeg"].contains(input.pathExtension.lowercased()) {
            let output = OutputNaming.outputURL(for: input, suffix: "small", pathExtension: "jpg", in: outputFolder)
            do { try FileManager.default.copyItem(at: input, to: output) } catch { throw ToolError.writeFailed(output.lastPathComponent) }
            return FitResult(input: input, output: output, inputBytes: inputBytes, outputBytes: inputBytes, metTarget: true)
        }
        var image = try ImageProcessor.loadUpright(source, maxPixelSize: min(fullLongest, 6000), name: name)
        // JPEG opens everywhere, so the result is always a .jpg (transparent images get a white background).
        let format: ImageFormat = .jpeg
        if ImageProcessor.hasAlpha(image) {
            image = try ImageProcessor.redraw(image, width: image.width, height: image.height, flattenOnWhite: true, name: name)
        }

        var best: Data?
        var smallest: Data?
        var longest = max(image.width, image.height)
        while true {
            let scaled = longest < max(image.width, image.height)
                ? try ImageProcessor.resized(image, longestSide: longest, name: name) : image
            if let data = try bestQuality(scaled, format: format, maxBytes: maxBytes) {
                best = data
                break
            }
            let lowest = try ImageProcessor.encode(scaled, format: format, quality: 0.3)
            if smallest == nil || lowest.count < smallest!.count { smallest = lowest }
            if longest <= 200 { break }
            longest = max(200, Int(Double(longest) * 0.8))
        }

        guard let data = best ?? smallest else { throw ToolError.unreadable(name) }
        let output = OutputNaming.outputURL(for: input, suffix: "small", pathExtension: format.fileExtension, in: outputFolder)
        do { try data.write(to: output) } catch { throw ToolError.writeFailed(output.lastPathComponent) }
        return FitResult(input: input, output: output, inputBytes: inputBytes,
                         outputBytes: FileInfo.size(of: output), metTarget: best != nil)
    }

    /// Highest quality (binary search) whose encoded size fits, or nil if even low quality is too big.
    static func bestQuality(_ image: CGImage, format: ImageFormat, maxBytes: Int64) throws -> Data? {
        let top = try ImageProcessor.encode(image, format: format, quality: 0.92)
        if Int64(top.count) <= maxBytes { return top }
        var low = 0.3, high = 0.92
        var found: Data?
        let floor = try ImageProcessor.encode(image, format: format, quality: low)
        guard Int64(floor.count) <= maxBytes else { return nil }
        found = floor
        for _ in 0..<6 {
            let mid = (low + high) / 2
            let data = try ImageProcessor.encode(image, format: format, quality: mid)
            if Int64(data.count) <= maxBytes {
                found = data
                low = mid
            } else {
                high = mid
            }
        }
        return found
    }

    // MARK: PDFs

    public static func fitPDF(_ input: URL, maxBytes: Int64, outputFolder: URL? = nil) throws -> FitResult {
        let document = try PDFTools.open(input)
        let inputBytes = FileInfo.size(of: input)
        let output = OutputNaming.outputURL(for: input, suffix: "small", pathExtension: "pdf", in: outputFolder)
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("OneTool-fit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        // Already small enough: just copy, so the user still gets a file to send.
        if inputBytes <= maxBytes {
            do { try FileManager.default.copyItem(at: input, to: output) } catch { throw ToolError.writeFailed(output.lastPathComponent) }
            return FitResult(input: input, output: output, inputBytes: inputBytes, outputBytes: inputBytes, metTarget: true)
        }

        var candidates: [URL] = []
        // 1. Light: keeps text selectable.
        let light = scratch.appendingPathComponent("light.pdf")
        let options: [PDFDocumentWriteOption: Any] = [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true]
        if document.write(to: light, withOptions: options) { candidates.append(light) }
        // 2. Then pages become images, from sharp to small.
        let steps: [(dpi: Double, quality: Double)] = [(150, 0.7), (150, 0.5), (120, 0.5), (96, 0.45), (72, 0.4), (60, 0.3)]
        var chosen: URL? = candidates.first { FileInfo.size(of: $0) <= maxBytes }
        if chosen == nil {
            for (index, step) in steps.enumerated() {
                let url = scratch.appendingPathComponent("step\(index).pdf")
                try PDFTools.rasterize(document, dpi: step.dpi, quality: step.quality, to: url)
                candidates.append(url)
                if FileInfo.size(of: url) <= maxBytes { chosen = url; break }
            }
        }
        guard let pick = chosen ?? candidates.min(by: { FileInfo.size(of: $0) < FileInfo.size(of: $1) }) else {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        do { try FileManager.default.moveItem(at: pick, to: output) } catch { throw ToolError.writeFailed(output.lastPathComponent) }
        return FitResult(input: input, output: output, inputBytes: inputBytes,
                         outputBytes: FileInfo.size(of: output), metTarget: chosen != nil)
    }

    // MARK: Videos

    /// Presets from big to small; the first export that fits is kept.
    static let videoLadder: [String] = [
        AVAssetExportPreset1920x1080, AVAssetExportPreset1280x720, AVAssetExportPreset960x540,
        AVAssetExportPreset640x480, AVAssetExportPresetLowQuality,
    ]

    /// Index in `videoLadder` to try first, from the bitrate the target allows.
    static func firstVideoStep(maxBytes: Int64, seconds: Double) -> Int {
        guard seconds > 0 else { return 0 }
        let megabitsPerSecond = Double(maxBytes) * 8 / seconds / 1_000_000
        switch megabitsPerSecond {
        case 8...: return 0
        case 4..<8: return 1
        case 2..<4: return 2
        case 1..<2: return 3
        default: return 4
        }
    }

    public static func fitVideo(_ input: URL, maxBytes: Int64, outputFolder: URL? = nil,
                                progress: ((Double) -> Void)? = nil) async throws -> FitResult {
        let inputBytes = FileInfo.size(of: input)
        // Already an MP4 under the limit: keep it as it is rather than re-encoding it.
        if inputBytes <= maxBytes, input.pathExtension.lowercased() == "mp4" {
            let output = OutputNaming.outputURL(for: input, suffix: "small", pathExtension: "mp4", in: outputFolder)
            do { try FileManager.default.copyItem(at: input, to: output) } catch { throw ToolError.writeFailed(output.lastPathComponent) }
            progress?(1)
            return FitResult(input: input, output: output, inputBytes: inputBytes, outputBytes: inputBytes, metTarget: true)
        }
        let asset = AVURLAsset(url: input)
        let seconds = (try? await asset.load(.duration).seconds) ?? 0
        let output = OutputNaming.outputURL(for: input, suffix: "small", pathExtension: "mp4", in: outputFolder)
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("OneTool-fit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        let start = firstVideoStep(maxBytes: maxBytes, seconds: seconds)
        let steps = Array(videoLadder[start...])
        var smallest: URL?
        var fitted: URL?
        for (index, preset) in steps.enumerated() {
            let url = scratch.appendingPathComponent("step\(index).mp4")
            let base = Double(index) / Double(steps.count)
            do {
                let stepCount = Double(steps.count)
                try await MediaTools.export(input, presetName: preset, fileType: .mp4, to: url,
                                            progress: { value in progress?(base + value / stepCount) })
            } catch ToolError.cancelled {
                throw ToolError.cancelled
            } catch {
                continue // this preset isn't available for this video; try the next one
            }
            if smallest == nil || FileInfo.size(of: url) < FileInfo.size(of: smallest!) { smallest = url }
            if FileInfo.size(of: url) <= maxBytes { fitted = url; break }
        }
        guard let pick = fitted ?? smallest else {
            throw ToolError.unsupported("“\(input.lastPathComponent)” can’t be re-encoded on this Mac.")
        }
        do { try FileManager.default.moveItem(at: pick, to: output) } catch { throw ToolError.writeFailed(output.lastPathComponent) }
        progress?(1)
        return FitResult(input: input, output: output, inputBytes: inputBytes,
                         outputBytes: FileInfo.size(of: output), metTarget: fitted != nil)
    }
}
