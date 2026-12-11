import AppKit
import OneToolKit
import SwiftUI

/// Paste a link, pick video or sound, download. The yt-dlp helper ships inside the app.
struct DownloadVideoView: View {
    enum Quality: String, CaseIterable, Identifiable {
        case best, small, sound
        var id: String { rawValue }
        var title: String {
            switch self {
            case .best: return "Video (HD)"
            case .small: return "Video (smaller)"
            case .sound: return "Sound only"
            }
        }
        var note: String {
            switch self {
            case .best: return "Up to 1080p, as an MP4 that plays everywhere."
            case .small: return "Up to 720p. A smaller file that downloads faster."
            case .sound: return "Just the sound, as an M4A file. Good for music, talks and podcasts."
            }
        }
        var choice: DownloadChoice {
            switch self {
            case .best: return .video(maxHeight: 1080)
            case .small: return .video(maxHeight: 720)
            case .sound: return .audio
            }
        }
    }

    @AppStorage("downloadQuality") private var quality: Quality = .best
    @AppStorage("downloadFolder") private var folderPath = ""
    @State private var link = ""
    @State private var progress: Double?
    @State private var saved: URL?
    @State private var errorMessage: String?
    @State private var task: Task<Void, Never>?

    private var isRunning: Bool { progress != nil }
    private var linkIsValid: Bool { VideoDownloader.isLink(link) }

    /// Settings → "Save results to", else the Downloads folder.
    private var folder: URL {
        if !folderPath.isEmpty, FileInfo.isDirectory(URL(fileURLWithPath: folderPath)) { return URL(fileURLWithPath: folderPath) }
        if let path = UserDefaults.standard.string(forKey: PrefKey.defaultOutputFolder), !path.isEmpty,
           FileInfo.isDirectory(URL(fileURLWithPath: path)) { return URL(fileURLWithPath: path) }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    private static var helper: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/yt-dlp")
    }

    var body: some View {
        ToolPage {
            ToolHeader(tool: .downloadVideo)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeading(title: "1  Paste the link")
                HStack(spacing: Theme.Space.s) {
                    TextField("https://www.youtube.com/watch?v=…", text: $link)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(start)
                        .disabled(isRunning)
                    Button("Paste") { paste() }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(isRunning)
                }
                .frame(maxWidth: 560)
                if !link.isEmpty && !linkIsValid {
                    Text("That doesn’t look like a link. Copy the address from your browser, then click Paste.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.warning)
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeading(title: "2  Choose what to save")
                Picker("Save", selection: $quality) {
                    ForEach(Quality.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .disabled(isRunning)
                Text(quality.note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeading(title: "3  Download")
                status
                Text("This tool uses the internet to get the video. Nothing of yours is uploaded. Only save videos you have the right to keep.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } bar: {
            BottomBar {
                Menu {
                    Button("Downloads folder") { folderPath = "" }
                    Button("Choose Folder…") { chooseFolder() }
                } label: {
                    Label("Save to \(folder.lastPathComponent)", systemImage: "folder")
                        .font(.system(size: 12))
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .fixedSize()
                .foregroundStyle(Theme.secondaryInk)
                .tint(Theme.secondaryInk)
                .disabled(isRunning)
                Spacer()
                if isRunning {
                    Button("Stop") { task?.cancel() }
                        .buttonStyle(QuietButtonStyle())
                } else {
                    Button("Download") { start() }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!linkIsValid)
                }
            }
        }
        .navigationTitle(ToolID.downloadVideo.title)
        .onDisappear { task?.cancel() }
    }

    @ViewBuilder private var status: some View {
        if let progress {
            HStack(spacing: Theme.Space.m) {
                ProgressView(value: progress)
                    .frame(maxWidth: 320)
                Text(progress < 0.01 ? "Finding the video…" : "\(Int(progress * 100))%")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryInk)
            }
        } else if let saved {
            HStack(spacing: Theme.Space.m) {
                Label(saved.lastPathComponent, systemImage: "checkmark.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.highlight)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(FileInfo.formatted(FileInfo.size(of: saved)))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                Button("Open") { NSWorkspace.shared.open(saved) }
                    .buttonStyle(TextLinkStyle())
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                    .buttonStyle(TextLinkStyle())
            }
            .font(.system(size: 13))
        } else if let errorMessage {
            Label(errorMessage, systemImage: "exclamationmark.triangle")
                .font(.system(size: 13))
                .foregroundStyle(Theme.warning)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(linkIsValid ? "Ready. Click Download, or press ⌘↩." : "Paste a link first.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryInk)
        }
    }

    private func paste() {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        link = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url { folderPath = url.path }
    }

    private func start() {
        guard linkIsValid, !isRunning else { return }
        let downloader = VideoDownloader(helper: Self.helper)
        let link = link, choice = quality.choice, folder = folder
        saved = nil
        errorMessage = nil
        progress = 0
        task = Task {
            do {
                let result = try await downloader.download(link, choice: choice, to: folder) { value in
                    Task { @MainActor in if progress != nil { progress = max(progress ?? 0, value) } }
                }
                saved = result.output
                RecentResults.shared.record([result.output])
            } catch ToolError.cancelled {
                errorMessage = "Stopped. Nothing was saved."
            } catch is CancellationError {
                errorMessage = "Stopped. Nothing was saved."
            } catch {
                errorMessage = error.localizedDescription
            }
            progress = nil
        }
    }
}
