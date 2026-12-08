import AVFoundation
import Foundation

public enum VideoPreset: String, CaseIterable, Identifiable, Sendable {
    case hevcHighest, hevc1080, h264_1080, h264_720, h264_540

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .hevcHighest: return "Best quality (HEVC)"
        case .hevc1080: return "1080p HEVC — small, modern devices"
        case .h264_1080: return "1080p H.264 — plays everywhere"
        case .h264_720: return "720p H.264 — great for sharing"
        case .h264_540: return "540p H.264 — smallest"
        }
    }

    var avPreset: String {
        switch self {
        case .hevcHighest: return AVAssetExportPresetHEVCHighestQuality
        case .hevc1080: return AVAssetExportPresetHEVC1920x1080
        case .h264_1080: return AVAssetExportPreset1920x1080
        case .h264_720: return AVAssetExportPreset1280x720
        case .h264_540: return AVAssetExportPreset960x540
        }
    }
}

public enum MediaTools {
    public static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "3gp"]

    /// Re-encodes a video with the Mac's hardware encoder. Output is always .mp4.
    public static func compressVideo(
        _ input: URL,
        preset: VideoPreset,
        outputFolder: URL? = nil,
        progress: ((Double) -> Void)? = nil
    ) async throws -> URL {
        let output = OutputNaming.outputURL(for: input, suffix: "compressed", pathExtension: "mp4", in: outputFolder)
        try await export(input, presetName: preset.avPreset, fileType: .mp4, to: output, progress: progress)
        return output
    }

    /// Saves the audio track of a video (or audio file) as .m4a.
    public static func extractAudio(_ input: URL, outputFolder: URL? = nil, progress: ((Double) -> Void)? = nil) async throws -> URL {
        let asset = AVURLAsset(url: input)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else {
            throw ToolError.invalidInput("“\(input.lastPathComponent)” has no sound to extract.")
        }
        let output = OutputNaming.outputURL(for: input, suffix: nil, pathExtension: "m4a", in: outputFolder)
        try await export(input, presetName: AVAssetExportPresetAppleM4A, fileType: .m4a, to: output, progress: progress)
        return output
    }

    static func export(_ input: URL, presetName: String, fileType: AVFileType, to output: URL,
                       timeRange: CMTimeRange? = nil, progress: ((Double) -> Void)?) async throws {
        let asset = AVURLAsset(url: input)
        let name = input.lastPathComponent
        guard (try? await asset.load(.isExportable)) == true else { throw ToolError.unreadable(name) }
        guard await AVAssetExportSession.compatibility(ofExportPreset: presetName, with: asset, outputFileType: fileType),
              let session = AVAssetExportSession(asset: asset, presetName: presetName) else {
            throw ToolError.unsupported("“\(name)” can’t be converted with this setting on this Mac. Try another option.")
        }
        session.outputURL = output
        session.outputFileType = fileType
        session.shouldOptimizeForNetworkUse = true
        if let timeRange { session.timeRange = timeRange }

        let monitor = Task {
            while !Task.isCancelled {
                progress?(Double(session.progress))
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        await session.export()
        monitor.cancel()

        switch session.status {
        case .completed:
            progress?(1)
        case .cancelled:
            try? FileManager.default.removeItem(at: output)
            throw ToolError.cancelled
        default:
            try? FileManager.default.removeItem(at: output)
            let reason = session.error?.localizedDescription ?? "Unknown error"
            throw ToolError.externalToolFailed(tool: "Video export", message: reason)
        }
    }
}
