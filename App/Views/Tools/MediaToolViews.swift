import OneToolKit
import SwiftUI

struct VideoCompressView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.videoCompress.inputPolicy)
    @State private var preset: VideoPreset = .h264_1080

    var body: some View {
        ToolScaffold(tool: .videoCompress, model: model, actionTitle: "Compress") {
            Picker("Quality", selection: $preset) {
                ForEach(VideoPreset.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.radioGroup)
            Text("Saved as .mp4. Videos are never made larger than their original resolution.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let preset = self.preset
            model.runEach { url, folder, progress in
                let before = FileInfo.size(of: url)
                let output = try await MediaTools.compressVideo(url, preset: preset, outputFolder: folder, progress: progress)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(FileInfo.comparison(from: before, to: FileInfo.size(of: output)))")
            }
        }
    }
}

struct ExtractAudioView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.extractAudio.inputPolicy)

    var body: some View {
        ToolScaffold(tool: .extractAudio, model: model, actionTitle: "Extract Audio") {
            Text("The sound is saved as high-quality AAC in an .m4a file, which plays in Music, QuickTime and on iPhone.")
                .foregroundStyle(.secondary)
        } run: {
            model.runEach { url, folder, progress in
                let output = try await MediaTools.extractAudio(url, outputFolder: folder, progress: progress)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(FileInfo.formatted(FileInfo.size(of: output)))")
            }
        }
    }
}

// MARK: - Transcribe Speech

struct TranscribeView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.transcribe.inputPolicy)
    @State private var language: Locale = TranscribeView.defaultLanguage

    /// The Mac's own language and region when it can be transcribed offline, then the main kind of that language
    /// (en-US, pl-PL, de-DE…), then English.
    private static var defaultLanguage: Locale {
        let all = Transcriber.languages
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let region = Locale.current.region?.identifier ?? ""
        let main = language == "en" ? "en-US" : "\(language)-\(language.uppercased())"
        func id(_ locale: Locale) -> String { locale.identifier.replacingOccurrences(of: "_", with: "-") }
        return all.first { id($0) == "\(language)-\(region)" }
            ?? all.first { id($0) == main }
            ?? all.first { $0.language.languageCode?.identifier == language }
            ?? all.first { id($0) == "en-US" }
            ?? all.first ?? Locale(identifier: "en-US")
    }

    var body: some View {
        ToolScaffold(tool: .transcribe, model: model, actionTitle: "Transcribe") {
            Picker("Language spoken", selection: $language) {
                ForEach(Transcriber.languages, id: \.identifier) { Text(Transcriber.name(of: $0)).tag($0) }
            }
            .fixedSize()
            .tint(Theme.ink) // menu text in ink, not the accent green
            Text("The text is saved as a .txt file next to each recording. The first time, macOS asks to allow Speech Recognition.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let language = language
            model.runEach { url, folder, _ in
                guard await Transcriber.requestAccess() else {
                    throw ToolError.unsupported("Speech Recognition is off for One Tool. Turn it on in System Settings › Privacy & Security › Speech Recognition.")
                }
                let result = try await Transcriber.transcribe(url, locale: language, outputFolder: folder)
                let words = result.text.split(whereSeparator: \.isWhitespace).count
                return JobOutput(files: [result.output], detail: "\(result.output.lastPathComponent) · \(words) words")
            }
        }
    }
}
