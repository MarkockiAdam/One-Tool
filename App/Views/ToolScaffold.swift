import AppKit
import OneToolKit
import SwiftUI
import UniformTypeIdentifiers

/// The layout every tool shares: header → drop area → options → run button → results.
struct ToolScaffold<Options: View>: View {
    let tool: ToolID
    @ObservedObject var model: FileJobModel
    let actionTitle: String
    let canRun: Bool
    let allowsAutoRun: Bool
    let options: Options
    let run: () -> Void
    @EnvironmentObject private var appState: AppState

    init(tool: ToolID, model: FileJobModel, actionTitle: String, canRun: Bool = true, allowsAutoRun: Bool = true,
         @ViewBuilder options: () -> Options, run: @escaping () -> Void) {
        self.tool = tool
        self.model = model
        self.actionTitle = actionTitle
        self.canRun = canRun
        self.allowsAutoRun = allowsAutoRun
        self.options = options()
        self.run = run
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ToolHeader(tool: tool)
                InputArea(model: model)
                if !model.inputs.isEmpty {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 14) {
                            options
                            OutputFolderPicker(model: model)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    } label: {
                        Text("Options").font(.headline)
                    }
                    RunBar(model: model, title: actionTitle, enabled: canRun, run: run)
                }
                if !model.results.isEmpty {
                    ResultsView(model: model)
                        .id("results")
                }
            }
            .padding(28)
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: model.isRunning) { _, running in
            // Bring the results into view when a run finishes, so the outcome is never hidden below the fold.
            guard !running, !model.results.isEmpty else { return }
            withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("results", anchor: .bottom) }
        }
        }
        .navigationTitle(tool.title)
        .onAppear {
            model.add(appState.takePendingFiles())
            if allowsAutoRun, appState.takeAutoRun(), !model.inputs.isEmpty {
                // Let the options settle for one runloop before the automated run.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { run() }
            }
        }
    }
}

struct ToolHeader: View {
    let tool: ToolID

    var body: some View {
        HStack(spacing: 16) {
            ToolIcon(tool: tool, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(tool.title).font(.title.weight(.bold))
                Text(tool.subtitle).font(.title3).foregroundStyle(.secondary)
            }
        }
    }
}

enum FileDrop {
    /// Loads file URLs from a drop, keeping the order they were dragged in.
    static func load(_ providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        final class Box: @unchecked Sendable {
            var urls: [URL?]
            let lock = NSLock()
            init(count: Int) { urls = Array(repeating: nil, count: count) }
        }
        let box = Box(count: providers.count)
        let group = DispatchGroup()
        for (index, provider) in providers.enumerated() {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                box.lock.lock()
                box.urls[index] = url
                box.lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(box.urls.compactMap { $0 }) }
    }
}

struct InputArea: View {
    @ObservedObject var model: FileJobModel
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                if model.inputs.isEmpty {
                    emptyState
                } else {
                    FileListView(model: model)
                    Divider()
                    footer
                }
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04)))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.3),
                                  style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: model.inputs.isEmpty ? [7, 5] : []))
            )
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                FileDrop.load(providers) { model.add($0) }
                return true
            }

            if let notice = model.notice {
                Label(notice, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Color.accentColor)
            Text(model.policy.hint).font(.title3.weight(.medium))
            Text("or").foregroundStyle(.secondary)
            Button(model.policy.allowsMultiple ? "Choose Files…" : "Choose File…") { model.chooseFiles() }
                .controlSize(.large)
                .keyboardShortcut("o", modifiers: .command)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    private var footer: some View {
        HStack {
            if model.policy.allowsMultiple {
                Button { model.chooseFiles() } label: { Label("Add More…", systemImage: "plus") }
            } else {
                Button("Choose Another…") { model.chooseFiles() }
            }
            Spacer()
            Text("\(model.inputs.count) item\(model.inputs.count == 1 ? "" : "s") · \(FileInfo.formatted(model.totalInputBytes))")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Button("Clear") { model.clear() }
                .disabled(model.isRunning)
        }
        .padding(10)
    }
}

struct FileListView: View {
    @ObservedObject var model: FileJobModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(model.inputs.enumerated()), id: \.element) { index, url in
                    FileRow(url: url, index: index, model: model)
                    if index < model.inputs.count - 1 { Divider().padding(.leading, 52) }
                }
            }
        }
        .frame(minHeight: 60, maxHeight: model.inputs.count > 5 ? 280 : CGFloat(model.inputs.count) * 50 + 8)
    }
}

private struct FileRow: View {
    let url: URL
    let index: Int
    @ObservedObject var model: FileJobModel

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Text(FileInfo.formatted(FileInfo.size(of: url)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.policy.isOrdered {
                Button { model.move(url, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(index == 0)
                    .help("Move up")
                Button { model.move(url, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(index == model.inputs.count - 1)
                    .help("Move down")
            }
            Button { model.remove(url) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .buttonStyle(.plain)
                .help("Remove")
                .disabled(model.isRunning)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct OutputFolderPicker: View {
    @ObservedObject var model: FileJobModel

    var body: some View {
        HStack {
            Text("Save to")
            Menu {
                Button("Same folder as the original") { model.outputFolder = nil }
                Button("Choose Folder…") { model.chooseOutputFolder() }
            } label: {
                Label(model.outputFolder?.lastPathComponent ?? "Same folder as the original",
                      systemImage: model.outputFolder == nil ? "folder" : "folder.fill")
            }
            .fixedSize()
            Spacer()
        }
        .help("Originals are never changed or overwritten.")
    }
}

struct RunBar: View {
    @ObservedObject var model: FileJobModel
    let title: String
    let enabled: Bool
    let run: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if model.isRunning {
                ProgressView(value: model.progress)
                    .frame(maxWidth: 260)
                Text("\(Int(model.progress * 100))%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Stop") { model.cancel() }
            }
            Spacer()
            Button(action: run) {
                Text(model.isRunning ? "Working…" : title)
                    .frame(minWidth: 120)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(model.isRunning || !enabled)
        }
    }
}

struct ResultsView: View {
    @ObservedObject var model: FileJobModel

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(model.results) { result in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: result.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(result.isError ? Color.orange : Color.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.title).lineLimit(1).truncationMode(.middle)
                            Text(result.detail)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Spacer()
                        if !result.files.isEmpty {
                            Button("Show in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting(result.files)
                            }
                            .buttonStyle(.link)
                        }
                    }
                    .padding(.vertical, 8)
                    if result.id != model.results.last?.id { Divider() }
                }
            }
            .padding(.horizontal, 8)
        } label: {
            HStack {
                Text(summary).font(.headline)
                Spacer()
                if model.allOutputFiles.count > 1 {
                    Button("Show All in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting(model.allOutputFiles)
                    }
                }
            }
        }
    }

    private var summary: String {
        let failed = model.results.filter(\.isError).count
        if model.isRunning { return "Results so far" }
        if failed == 0 { return "Done" }
        return failed == model.results.count ? "Something went wrong" : "Done, with \(failed) problem\(failed == 1 ? "" : "s")"
    }
}
