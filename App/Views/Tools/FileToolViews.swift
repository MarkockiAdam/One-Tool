import OneToolKit
import SwiftUI

struct ZipView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.zip.inputPolicy)
    @State private var fileName = ""

    var body: some View {
        ToolScaffold(tool: .zip, model: model, actionTitle: "Create Zip") {
            HStack {
                Text("File name")
                TextField(defaultName, text: $fileName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                Text(".zip").foregroundStyle(.secondary)
            }
            Text("Zips made here open with a double-click on Mac and Windows.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = trimmed.replacingOccurrences(of: "/", with: "-")
            model.runAll(title: "\(name.isEmpty ? defaultName : name).zip") { inputs, folder, _ in
                let output = name.isEmpty
                    ? ArchiveTools.defaultZipURL(for: inputs, in: folder)
                    : OutputNaming.uniqueURL(in: folder ?? inputs[0].deletingLastPathComponent(), baseName: name, pathExtension: "zip")
                try await ArchiveTools.zip(inputs, to: output)
                let before = inputs.reduce(Int64(0)) { $0 + FileInfo.size(of: $1) }
                return JobOutput(files: [output], detail: FileInfo.comparison(from: before, to: FileInfo.size(of: output)))
            }
        }
    }

    private var defaultName: String {
        model.inputs.count == 1 ? model.inputs[0].deletingPathExtension().lastPathComponent : "Archive"
    }
}

struct UnzipView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.unzip.inputPolicy)

    var body: some View {
        ToolScaffold(tool: .unzip, model: model, actionTitle: "Extract") {
            Text("Each archive is extracted next to it (or into the folder you choose). Supports zip, 7z, rar, tar, tar.gz, tar.bz2, tar.xz.")
                .foregroundStyle(.secondary)
        } run: {
            model.runEach { url, folder, _ in
                let output = try await ArchiveTools.extract(url, outputFolder: folder)
                return JobOutput(files: [output], detail: "Extracted to “\(output.lastPathComponent)”")
            }
        }
    }
}

struct SplitFileView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.splitFile.inputPolicy)
    @State private var partMB = 25
    @State private var customMB = 50

    private struct Preset: Identifiable {
        let title: String
        let megabytes: Int
        var id: Int { megabytes }
    }

    private let presets = [
        Preset(title: "10 MB", megabytes: 10), Preset(title: "25 MB — email attachments", megabytes: 25),
        Preset(title: "100 MB", megabytes: 100), Preset(title: "500 MB", megabytes: 500),
        Preset(title: "1 GB", megabytes: 1024), Preset(title: "4 GB — FAT32 USB drives", megabytes: 4095),
    ]

    var body: some View {
        ToolScaffold(tool: .splitFile, model: model, actionTitle: "Split") {
            Picker("Part size", selection: $partMB) {
                ForEach(presets) { Text($0.title).tag($0.megabytes) }
                Divider()
                Text("Custom").tag(0)
            }
            .fixedSize()
            .tint(Theme.ink) // menu text in ink, not the accent green
            if partMB == 0 {
                HStack {
                    Text("Custom size")
                    TextField("MB", value: $customMB, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    Text("MB")
                }
            }
            Text("Parts are named file.001, file.002… Rebuild with “Join Split Files”, 7-Zip, or Terminal: cat file.* > file")
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        } run: {
            let megabytes = partMB == 0 ? max(1, customMB) : partMB
            let bytes = Int64(megabytes) * 1024 * 1024
            model.runEach { url, folder, progress in
                let parts = try FileSplitter.split(url, partSize: bytes, outputFolder: folder, progress: progress)
                return JobOutput(files: parts, detail: "\(parts.count) parts in “\(parts.first?.deletingLastPathComponent().lastPathComponent ?? "")”")
            }
        }
    }
}

struct JoinFilesView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.joinFiles.inputPolicy)

    var body: some View {
        ToolScaffold(tool: .joinFiles, model: model, actionTitle: "Join") {
            Text("Drop just one part of each set — One Tool finds the others in the same folder and checks none are missing.")
                .foregroundStyle(.secondary)
        } run: {
            model.runEach { url, folder, progress in
                let parts = try FileSplitter.parts(matching: url)
                let output = try FileSplitter.join(url, outputFolder: folder, progress: progress)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) rebuilt from \(parts.count) parts · \(FileInfo.formatted(FileInfo.size(of: output)))")
            }
        }
    }
}
