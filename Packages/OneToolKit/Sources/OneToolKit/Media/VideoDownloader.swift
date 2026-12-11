import AVFoundation
import Foundation

/// What to save from a video link.
public enum DownloadChoice: Hashable, Sendable {
    /// The video with sound, at most this many lines tall (720, 1080…).
    case video(maxHeight: Int)
    /// Only the sound, as an .m4a file.
    case audio

    /// yt-dlp's format choice. H.264 video and AAC sound in MP4 play everywhere on a Mac and join without ffmpeg.
    var format: String {
        switch self {
        case .video(let height):
            return "bv*[ext=mp4][vcodec^=avc1][height<=\(height)]+ba[ext=m4a]/b[ext=mp4][height<=\(height)]/b[ext=mp4]"
        case .audio:
            return "ba[ext=m4a]/ba[ext=mp4]"
        }
    }
}

public struct DownloadResult: Sendable {
    public let output: URL
    public let title: String
}

/// Saves a video from YouTube (and many other sites) using the yt-dlp helper that ships inside the app.
/// yt-dlp gets the picture and the sound; One Tool joins them with AVFoundation, so no ffmpeg is needed.
public struct VideoDownloader: Sendable {
    public let helper: URL

    public init(helper: URL) {
        self.helper = helper
    }

    /// True for text that looks like a web link.
    public static func isLink(_ text: String) -> Bool {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, host.contains(".") else { return false }
        return true
    }

    public func download(_ link: String, choice: DownloadChoice, to folder: URL,
                         progress: (@Sendable (Double) -> Void)? = nil) async throws -> DownloadResult {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isLink(link) else { throw ToolError.invalidInput("Paste a full link, starting with https://") }
        guard FileManager.default.isExecutableFile(atPath: helper.path) else {
            throw ToolError.unsupported("The download helper is missing from One Tool. Download One Tool again from the website.")
        }

        // Work in a private temporary folder, then move only the finished file out.
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("OneTool-download-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let arguments = [
            "--no-playlist", "--no-warnings", "--newline", "--progress", "--no-mtime", "--ignore-config",
            "-f", choice.format,
            "-P", work.path,
            "-o", "%(title).150B.%(ext)s",
            "--progress-template", "download:OT %(info.format_id)s %(progress._percent_str)s",
            "--", link,
        ]
        let streams = choice == .audio ? 1.0 : 2.0
        let share = choice == .audio ? 1.0 : 0.95 // the last 5% is joining picture and sound
        let tracker = ProgressTracker()
        try await run(arguments) { line in
            guard let step = Self.parseProgress(line) else { return }
            let done = tracker.update(format: step.format, fraction: step.fraction)
            progress?(min(done / streams, 1) * share)
        }

        let files = (try? FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)) ?? []
        let finished = files.filter { !["part", "ytdl", "temp"].contains($0.pathExtension) }
        guard let first = finished.first else { throw ToolError.invalidInput("Nothing was downloaded. Check the link and try again.") }
        let title = Self.title(of: first)

        let result: URL
        if finished.count == 1 {
            result = first
        } else if let video = finished.first(where: { $0.pathExtension == "mp4" }),
                  let audio = finished.first(where: { $0.pathExtension == "m4a" }) {
            result = work.appendingPathComponent("joined.mp4")
            try await Self.join(video: video, audio: audio, to: result)
        } else {
            throw ToolError.unsupported("This video came in a form One Tool can’t join. Try “Sound only”, or a lower quality.")
        }

        let output = OutputNaming.uniqueURL(in: folder, baseName: title, pathExtension: result.pathExtension)
        do {
            try FileManager.default.moveItem(at: result, to: output)
        } catch {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        progress?(1)
        return DownloadResult(output: output, title: title)
    }

    // MARK: Reading yt-dlp's output

    struct Step: Equatable {
        let format: String
        let fraction: Double
    }

    /// Reads our progress lines, e.g. "OT 137  42.5%".
    static func parseProgress(_ line: String) -> Step? {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 3, parts[0] == "OT", let last = parts.last, last.hasSuffix("%"),
              let percent = Double(last.dropLast()) else { return nil }
        return Step(format: String(parts[1]), fraction: min(max(percent / 100, 0), 1))
    }

    /// Turns yt-dlp's error into plain words.
    static func friendlyError(_ output: String) -> String {
        let text = output.lowercased()
        if text.contains("unsupported url") { return "One Tool can’t download from this link. Check that it opens a video." }
        if text.contains("private video") { return "This video is private, so it can’t be downloaded." }
        if text.contains("sign in to confirm your age") || text.contains("age-restricted") {
            return "This video needs you to sign in to YouTube to watch it, so One Tool can’t download it."
        }
        if text.contains("sign in to confirm you") { return "YouTube is asking to check you’re not a robot. Wait a few minutes and try again." }
        if text.contains("members-only") || text.contains("join this channel") { return "This video is only for channel members." }
        if text.contains("video unavailable") || text.contains("is unavailable") || text.contains("has been removed") || text.contains("not available") {
            return "This video isn’t available. It may have been removed, or be blocked in your country."
        }
        if text.contains("live event will begin") || text.contains("is live") || text.contains("premieres in") {
            return "This video is live or hasn’t started yet. Try again when it has finished."
        }
        if text.contains("requested format is not available") {
            return "This video has no version One Tool can save. Try a lower quality, or “Sound only”."
        }
        if text.contains("getaddrinfo") || text.contains("timed out") || text.contains("network is unreachable")
            || text.contains("unable to download webpage") || text.contains("connection") {
            return "Couldn’t reach the website. Check your internet connection and try again."
        }
        if text.contains("http error 403") || text.contains("http error 429") {
            return "The website refused the download. Wait a few minutes and try again. If it keeps happening, update One Tool."
        }
        let line = output.split(separator: "\n").last { $0.contains("ERROR:") }
            .map { $0.replacingOccurrences(of: "ERROR: ", with: "") } ?? ""
        return line.isEmpty ? "The download didn’t work. Check the link and try again." : "The download didn’t work: \(line)"
    }

    /// "Me at the zoo.f133.mp4" → "Me at the zoo"
    static func title(of file: URL) -> String {
        var name = file.deletingPathExtension().lastPathComponent
        if let dot = name.lastIndex(of: "."), name[name.index(after: dot)...].hasPrefix("f") {
            // yt-dlp marks a part with its format number, like ".f137" or ".f140-drc".
            let tail = name[name.index(dot, offsetBy: 2)...]
            if tail.first?.isNumber == true, tail.allSatisfy({ $0.isNumber || $0 == "-" || $0.isLetter }) { name = String(name[..<dot]) }
        }
        let cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Video" : cleaned
    }

    // MARK: Joining picture and sound

    /// Puts a video-only MP4 and a sound-only M4A into one MP4, without re-encoding.
    static func join(video: URL, audio: URL, to output: URL) async throws {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: video), audioAsset = AVURLAsset(url: audio)
        guard let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
              let audioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else {
            throw ToolError.unreadable(video.lastPathComponent)
        }
        let duration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        guard let v = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let a = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        try v.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)
        try a.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(duration, audioDuration)), of: audioTrack, at: .zero)
        v.preferredTransform = try await videoTrack.load(.preferredTransform)

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        session.outputURL = output
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        await session.export()
        guard session.status == .completed else {
            throw ToolError.externalToolFailed(tool: "Joining picture and sound",
                                               message: session.error?.localizedDescription ?? "Unknown error")
        }
    }

    // MARK: Running the helper

    private func run(_ arguments: [String], onLine: @escaping @Sendable (String) -> Void) async throws {
        let process = Process()
        process.executableURL = helper
        process.arguments = arguments
        // A clean, predictable environment: no user config, no surprise tools on PATH.
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "LANG": "en_US.UTF-8",
                               "TMPDIR": FileManager.default.temporaryDirectory.path]
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let log = OutputLog()
        let lines = LineSplitter(onLine: onLine)
        out.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            log.append(data)
            lines.feed(data)
        }
        err.fileHandleForReading.readabilityHandler = { handle in log.append(handle.availableData) }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { finished in
                    out.fileHandleForReading.readabilityHandler = nil
                    err.fileHandleForReading.readabilityHandler = nil
                    log.append(out.fileHandleForReading.readDataToEndOfFile())
                    log.append(err.fileHandleForReading.readDataToEndOfFile())
                    if finished.terminationReason == .uncaughtSignal {
                        continuation.resume(throwing: ToolError.cancelled)
                    } else if finished.terminationStatus != 0 {
                        continuation.resume(throwing: ToolError.invalidInput(Self.friendlyError(log.text)))
                    } else {
                        continuation.resume()
                    }
                }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: ToolError.unsupported("The download helper couldn’t start: \(error.localizedDescription)"))
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }
}

// MARK: - Small thread-safe helpers

private final class ProgressTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var order: [String] = []
    private var latest: Double = 0

    /// Returns streams finished so far plus the current one's share, e.g. 1.4 = first done, second 40%.
    func update(format: String, fraction: Double) -> Double {
        lock.lock(); defer { lock.unlock() }
        if !order.contains(format) { order.append(format) }
        let index = Double(order.firstIndex(of: format) ?? 0)
        latest = max(latest, index + fraction)
        return latest
    }
}

private final class OutputLog: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    func append(_ more: Data) { lock.lock(); data.append(more); lock.unlock() }
    var text: String { lock.lock(); defer { lock.unlock() }; return String(decoding: data, as: UTF8.self) }
}

private final class LineSplitter: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private let onLine: @Sendable (String) -> Void
    init(onLine: @escaping @Sendable (String) -> Void) { self.onLine = onLine }
    func feed(_ data: Data) {
        lock.lock()
        buffer.append(data)
        var lines: [String] = []
        while let newline = buffer.firstIndex(where: { $0 == 10 || $0 == 13 }) {
            lines.append(String(decoding: buffer[buffer.startIndex..<newline], as: UTF8.self))
            buffer.removeSubrange(buffer.startIndex...newline)
        }
        lock.unlock()
        lines.forEach(onLine)
    }
}
