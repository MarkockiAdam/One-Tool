import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Reads and writes times the way people type them: "83", "1:23", "1:02:03", "1:23.5".
public enum MediaTime {
    public static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard (1...3).contains(parts.count) else { return nil }
        var total = 0.0
        for (index, part) in parts.enumerated() {
            guard let value = Double(part), value >= 0, value.isFinite else { return nil }
            if index > 0 && value >= 60 { return nil } // "1:75" is a typo, not 2:15
            total = total * 60 + value
        }
        return total
    }

    public static func format(_ seconds: Double) -> String {
        let safe = seconds.isFinite ? max(0, seconds) : 0
        let whole = Int(safe)
        let hours = whole / 3600, minutes = (whole % 3600) / 60, secs = whole % 60
        let base = hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
        let tenths = Int(((safe - Double(whole)) * 10).rounded(.down))
        return tenths > 0 ? "\(base).\(tenths)" : base
    }
}

public struct GIFOptions: Equatable, Sendable {
    /// Frames per second (1…30). 10 looks smooth enough and keeps files small.
    public var fps: Int
    /// Longest side of the GIF in pixels.
    public var maxSize: Int
    public var start: Double
    /// `nil` means the end of the video. GIFs are capped at `maxSeconds`.
    public var end: Double?

    public static let maxSeconds = 20.0

    public init(fps: Int = 10, maxSize: Int = 480, start: Double = 0, end: Double? = nil) {
        self.fps = fps
        self.maxSize = maxSize
        self.start = start
        self.end = end
    }
}

extension MediaTools {
    /// Length in seconds, or nil if the file can't be read.
    public static func duration(of url: URL) async -> Double? {
        guard let time = try? await AVURLAsset(url: url).load(.duration), time.seconds.isFinite else { return nil }
        return time.seconds
    }

    // MARK: Trim

    /// Keeps only `start…end` of a video or audio file. Video is copied without re-encoding when possible (fast, no quality loss).
    public static func trim(_ input: URL, from start: Double, to end: Double?, outputFolder: URL? = nil,
                            progress: ((Double) -> Void)? = nil) async throws -> URL {
        let name = input.lastPathComponent
        let asset = AVURLAsset(url: input)
        let total = (try? await asset.load(.duration).seconds) ?? 0
        guard total.isFinite, total > 0 else { throw ToolError.unreadable(name) }
        guard start >= 0, start < total else {
            throw ToolError.invalidInput("The start time is after the end of “\(name)” (it is \(MediaTime.format(total)) long).")
        }
        let finish = min(end ?? total, total)
        guard finish - start >= 0.1 else { throw ToolError.invalidInput("Choose an end time after the start time.") }

        let hasVideo = !((try? await asset.loadTracks(withMediaType: .video)) ?? []).isEmpty
        let ext = input.pathExtension.lowercased()
        let preset: String
        let fileType: AVFileType
        let outputExtension: String
        if hasVideo {
            preset = AVAssetExportPresetPassthrough
            switch ext {
            case "mp4": fileType = .mp4; outputExtension = "mp4"
            case "m4v": fileType = .m4v; outputExtension = "m4v"
            default: fileType = .mov; outputExtension = "mov"
            }
        } else if ext == "m4a" {
            preset = AVAssetExportPresetPassthrough; fileType = .m4a; outputExtension = "m4a"
        } else {
            preset = AVAssetExportPresetAppleM4A; fileType = .m4a; outputExtension = "m4a"
        }

        let output = OutputNaming.outputURL(for: input, suffix: "trimmed", pathExtension: outputExtension, in: outputFolder)
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                end: CMTime(seconds: finish, preferredTimescale: 600))
        do {
            try await export(input, presetName: preset, fileType: fileType, to: output, timeRange: range, progress: progress)
        } catch ToolError.cancelled {
            throw ToolError.cancelled
        } catch {
            guard preset == AVAssetExportPresetPassthrough else { throw error }
            // Some files can't be copied as-is; re-encode them instead.
            let fallbackType: AVFileType = hasVideo ? fileType : .m4a
            let fallbackPreset = hasVideo ? AVAssetExportPresetHighestQuality : AVAssetExportPresetAppleM4A
            try await export(input, presetName: fallbackPreset, fileType: fallbackType, to: output, timeRange: range, progress: progress)
        }
        return output
    }

    // MARK: Video → GIF

    /// Turns a short part of a video into a looping GIF.
    public static func makeGIF(_ input: URL, options: GIFOptions = GIFOptions(), outputFolder: URL? = nil,
                               progress: ((Double) -> Void)? = nil) async throws -> URL {
        let name = input.lastPathComponent
        let asset = AVURLAsset(url: input)
        guard !((try? await asset.loadTracks(withMediaType: .video)) ?? []).isEmpty else {
            throw ToolError.invalidInput("“\(name)” has no picture to turn into a GIF.")
        }
        let total = (try? await asset.load(.duration).seconds) ?? 0
        guard total.isFinite, total > 0 else { throw ToolError.unreadable(name) }
        let start = min(max(0, options.start), total)
        let end = min(options.end ?? total, total, start + GIFOptions.maxSeconds)
        guard end - start >= 0.1 else { throw ToolError.invalidInput("Choose an end time after the start time.") }

        let fps = Double(min(max(options.fps, 1), 30))
        let frameCount = max(1, Int(((end - start) * fps).rounded()))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let side = CGFloat(max(64, options.maxSize))
        generator.maximumSize = CGSize(width: side, height: side)
        let tolerance = CMTime(seconds: 0.5 / fps, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let output = OutputNaming.outputURL(for: input, suffix: nil, pathExtension: "gif", in: outputFolder)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
            throw ToolError.unsupported("This Mac can’t save GIF images.")
        }
        let loop: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(destination, loop as CFDictionary)
        let delay = 1.0 / fps
        let frameProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay],
        ]

        var previous: CGImage?
        for index in 0..<frameCount {
            if Task.isCancelled {
                try? FileManager.default.removeItem(at: output)
                throw ToolError.cancelled
            }
            let time = CMTime(seconds: start + Double(index) / fps, preferredTimescale: 600)
            let frame = try? await generator.image(at: time).image
            // If one frame can't be read, repeat the last good one so the timing stays right.
            guard let image = frame ?? previous else {
                try? FileManager.default.removeItem(at: output)
                throw ToolError.unreadable(name)
            }
            CGImageDestinationAddImage(destination, image, frameProperties as CFDictionary)
            previous = image
            progress?(Double(index + 1) / Double(frameCount))
        }
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: output)
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        return output
    }
}
