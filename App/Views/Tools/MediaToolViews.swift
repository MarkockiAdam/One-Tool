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
