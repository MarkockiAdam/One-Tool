import AppKit
import OneToolKit
import SwiftUI
import UniformTypeIdentifiers

/// The screen every tool shares: title → your files → options → results, with the main button always visible at the bottom.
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

    private var hasFiles: Bool { !model.inputs.isEmpty }
    private var hasResults: Bool { !model.results.isEmpty }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.xl) {
                    ToolHeader(tool: tool)
                    // Three numbered steps, top to bottom, so it is always clear what to do next.
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        StepHeading(number: 1, title: hasFiles ? "Your files" : "Add your files", isDone: hasFiles)
                        FilesArea(model: model)
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        StepHeading(number: 2, title: "Choose how", isDone: hasResults, isActive: hasFiles)
                        if hasFiles {
                            VStack(alignment: .leading, spacing: 14) {
                                options
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            StepHint(text: "Your choices show here once you add files.")
                        }
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        StepHeading(number: 3, title: hasResults ? "Your results" : "Click \(actionTitle)",
                                    isDone: hasResults && !model.isRunning, isActive: hasFiles)
                        if hasResults {
                            ResultsView(model: model, showsSavings: tool.reducesSize)
                        } else if hasFiles {
                            StepHint(symbol: "arrow.down.right",
                                     text: "The \(actionTitle) button is at the bottom right. Or press ⌘↩.")
                        } else {
                            StepHint(text: "New files are saved next to the originals. The originals never change.")
                        }
                    }
                    .id("results")
                }
                .padding(.horizontal, Theme.Space.xxl)
                .padding(.top, Theme.Space.xl)
                .padding(.bottom, Theme.Space.xxl)
                .frame(maxWidth: Theme.contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.canvas)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ActionBar(model: model, title: actionTitle, enabled: canRun, makesFiles: tool.makesFiles, run: run)
            }
            .onChange(of: model.isRunning) { _, running in
                guard !running, !model.results.isEmpty else { return }
                model.finishUp(countsSavings: tool.reducesSize, isAutomated: appState.isAutomated)
                // Bring the results into view, so the outcome is never hidden below the fold.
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

/// Eyebrow (category), the tool's name, and what it does, in one line.
struct ToolHeader: View {
    let tool: ToolID

    var body: some View {
        PageTitle(eyebrowSymbol: tool.category.symbol, eyebrow: tool.category.title,
                  title: tool.title, subtitle: tool.subtitle)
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

// MARK: - Files

/// A drop well when empty; thumbnails of the files once added. The whole area accepts drops.
struct FilesArea: View {
    @ObservedObject var model: FileJobModel
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            DropWell(isTargeted: isTargeted, dashed: model.inputs.isEmpty,
                     onChoose: model.inputs.isEmpty ? { model.chooseFiles() } : nil) {
                if model.inputs.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 0) {
                        if model.policy.isOrdered {
                            OrderedFileList(model: model)
                        } else {
                            FileGrid(model: model)
                        }
                        Hairline()
                        footer
                    }
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                FileDrop.load(providers) { model.add($0) }
                return true
            }

            if let notice = model.notice {
                Label(notice, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.secondaryInk)
            VStack(spacing: 3) {
                Text(model.policy.hint)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.ink)
                Text("or click anywhere to choose")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .multilineTextAlignment(.center)
            Button(model.policy.allowsMultiple ? "Choose Files…" : "Choose File…") { model.chooseFiles() }
                .buttonStyle(QuietButtonStyle())
                .keyboardShortcut("o", modifiers: .command)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }

    private var footer: some View {
        HStack(spacing: Theme.Space.m) {
            Button {
                model.chooseFiles()
            } label: {
                Label(model.policy.allowsMultiple ? "Add More…" : "Choose Another…", systemImage: "plus")
            }
            .buttonStyle(QuietButtonStyle())
            .keyboardShortcut("o", modifiers: .command)
            Spacer()
            Button("Remove All") { model.clear() }
                .buttonStyle(TextLinkStyle())
                .disabled(model.isRunning)
        }
        .padding(.horizontal, Theme.Space.m)
        .padding(.vertical, 10)
    }
}

/// Files shown as thumbnails, like a Finder icon view.
private struct FileGrid: View {
    @ObservedObject var model: FileJobModel

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112, maximum: 140), spacing: Theme.Space.m)],
                  alignment: .leading, spacing: Theme.Space.m) {
            ForEach(model.inputs, id: \.self) { url in
                FileTile(url: url, model: model)
            }
        }
        .padding(Theme.Space.m)
    }
}

private struct FileTile: View {
    let url: URL
    @ObservedObject var model: FileJobModel
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 6) {
            FileThumbnail(url: url, side: 84)
            Text(url.lastPathComponent)
                .font(.system(size: 11))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(FileInfo.formatted(FileInfo.size(of: url)))
                .font(.system(size: 10))
                .foregroundStyle(Theme.secondaryInk)
                .monospacedDigit()
        }
        .padding(Theme.Space.s)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(isHovered ? Theme.surface : Color.clear))
        .overlay(alignment: .topTrailing) {
            if isHovered && !model.isRunning {
                Button { model.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .buttonStyle(.plain)
                .padding(4)
                .help("Remove")
                .accessibilityLabel("Remove \(url.lastPathComponent)")
            }
        }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Remove") { model.remove(url) }.disabled(model.isRunning)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(url.lastPathComponent), \(FileInfo.formatted(FileInfo.size(of: url)))")
    }
}

/// Files in a list you can reorder (merging and building PDFs, where order matters).
private struct OrderedFileList: View {
    @ObservedObject var model: FileJobModel

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.inputs.enumerated()), id: \.element) { index, url in
                HStack(spacing: Theme.Space.m) {
                    Text("\(index + 1)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryInk)
                        .monospacedDigit()
                        .frame(width: 20, alignment: .trailing)
                    FileThumbnail(url: url, side: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(url.lastPathComponent)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(FileInfo.formatted(FileInfo.size(of: url)))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    Spacer()
                    Button { model.move(url, by: -1) } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0 || model.isRunning)
                        .help("Move up")
                        .accessibilityLabel("Move \(url.lastPathComponent) up")
                    Button { model.move(url, by: 1) } label: { Image(systemName: "chevron.down") }
                        .disabled(index == model.inputs.count - 1 || model.isRunning)
                        .help("Move down")
                        .accessibilityLabel("Move \(url.lastPathComponent) down")
                    Button { model.remove(url) } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.secondaryInk)
                    }
                    .disabled(model.isRunning)
                    .help("Remove")
                    .accessibilityLabel("Remove \(url.lastPathComponent)")
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, 8)
                if index < model.inputs.count - 1 {
                    Hairline().padding(.leading, 84)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Bottom bar

/// Always visible: what's loaded, where results go, progress, and the one main button.
struct ActionBar: View {
    @ObservedObject var model: FileJobModel
    let title: String
    let enabled: Bool
    var makesFiles = true
    let run: () -> Void

    var body: some View {
        BottomBar {
                if model.isRunning {
                    ProgressView(value: model.progress)
                        .frame(maxWidth: 220)
                    Text("\(Int(model.progress * 100))%")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondaryInk)
                    Button("Stop") { model.cancel() }
                        .buttonStyle(TextLinkStyle())
                } else {
                    Text(summary)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(1)
                }
                Spacer()
                if makesFiles { OutputFolderPicker(model: model) }
                Button(action: run) {
                    Text(model.isRunning ? "Working…" : title)
                        .frame(minWidth: 96)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isRunning || !enabled || model.inputs.isEmpty)
                .help("⌘↩")
        }
    }

    private var summary: String {
        if model.inputs.isEmpty { return "Add files to start. Originals are never changed." }
        return "\(model.inputs.count) item\(model.inputs.count == 1 ? "" : "s") · \(FileInfo.formatted(model.totalInputBytes))"
    }
}

/// The pinned strip at the bottom of a tool: a hairline, then one row (summary · extras · the one primary button).
struct BottomBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26, *) {
            // A floating pane of Liquid Glass. The page scrolls on underneath it.
            // Corner radius = button radius + inner padding, so the corners nest.
            HStack(spacing: Theme.Space.m) { content }
                .padding(.leading, Theme.Space.l)
                .padding(.trailing, Theme.Space.s)
                .padding(.vertical, Theme.Space.s)
                .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.control + Theme.Space.s, style: .continuous),
                              tint: Theme.canvas.opacity(0.75))
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.m)
        } else {
            VStack(spacing: 0) {
                Hairline()
                HStack(spacing: Theme.Space.m) { content }
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, 10)
            }
            .background(.bar)
        }
    }
}

/// The page layout every tool shares (same margins and width), for tools that don't use `ToolScaffold`.
struct ToolPage<Content: View, Bar: View>: View {
    var maxWidth: CGFloat = Theme.contentWidth
    @ViewBuilder let content: Content
    @ViewBuilder let bar: Bar

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) { content }
                .padding(.horizontal, Theme.Space.xxl)
                .padding(.top, Theme.Space.xl)
                .padding(.bottom, Theme.Space.xxl)
                .frame(maxWidth: maxWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas)
        .safeAreaInset(edge: .bottom, spacing: 0) { bar }
    }
}

struct OutputFolderPicker: View {
    @ObservedObject var model: FileJobModel

    var body: some View {
        Menu {
            Button("Same folder as the original") { model.outputFolder = nil }
            Button("Choose Folder…") { model.chooseOutputFolder() }
        } label: {
            Label("Save to \(model.outputFolder?.lastPathComponent ?? "same folder")",
                  systemImage: model.outputFolder == nil ? "folder" : "folder.fill")
                .font(.system(size: 12))
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .foregroundStyle(Theme.secondaryInk)
        .tint(Theme.secondaryInk)
        .help("Originals are never changed or overwritten.")
    }
}

// MARK: - Results

struct ResultsView: View {
    @ObservedObject var model: FileJobModel
    /// Size-reducing tools say how much space was saved.
    var showsSavings = false

    private var failedCount: Int { model.results.filter(\.isError).count }
    private var showsBanner: Bool { !model.isRunning && failedCount == 0 }
    @State private var selectedID: UUID?

    /// The results that can be previewed, and the one on show (the first, until you click another row).
    private var previewable: [JobResult] { model.results.filter { ResultPreview($0) != nil } }
    private var shown: JobResult? {
        previewable.first { $0.id == selectedID } ?? previewable.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if showsBanner {
                DoneBanner(model: model, showsSavings: showsSavings)
            } else {
                SectionHeading(title: summary, trailing: model.allOutputFiles.count > 1 ? AnyView(
                    Button("Show All in Finder") { NSWorkspace.shared.activateFileViewerSelecting(model.allOutputFiles) }
                        .buttonStyle(TextLinkStyle())
                        .font(.system(size: 12))
                ) : nil)
            }
            if !model.isRunning, let shown, let preview = ResultPreview(shown) {
                ResultPreviewView(preview: preview)
                    .id(shown.id)
            }
            VStack(spacing: 0) {
                ForEach(model.results) { result in
                    // The banner already has the one Show in Finder button when there is a single file.
                    ResultRow(result: result, showsFinderLink: !(showsBanner && model.allOutputFiles.count == 1))
                        .padding(.horizontal, previewable.count > 1 ? Theme.Space.s : 0)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.control)
                                .fill(previewable.count > 1 && result.id == shown?.id ? Theme.surface : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            // With several results, click a row to preview it.
                            if ResultPreview(result) != nil { selectedID = result.id }
                        }
                    if result.id != model.results.last?.id { Hairline() }
                }
            }
            if model.allOutputFiles.count > 0 {
                Text("Tip: drag a result straight into Mail, Messages or a website.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
            }
        }
    }

    private var summary: String {
        let failed = failedCount
        if model.isRunning { return "Results so far" }
        if failed == 0 { return "Done" }
        return failed == model.results.count ? "Something went wrong" : "Done, with \(failed) problem\(failed == 1 ? "" : "s")"
    }
}

/// The big, calm "it worked" line: a tick, how many files, where they are, and one button to see them.
struct DoneBanner: View {
    @ObservedObject var model: FileJobModel
    var showsSavings = false

    private var files: [URL] { model.allOutputFiles }

    private var headline: String {
        switch files.count {
        case 0: return "Done"
        case 1: return "Done. Your file is ready."
        default: return "Done. \(files.count) files are ready."
        }
    }

    private var detail: String {
        var parts: [String] = []
        if showsSavings {
            let before = model.totalInputBytes
            let after = files.reduce(Int64(0)) { $0 + FileInfo.size(of: $1) }
            // Only when every file made one new file, so the numbers compare like with like.
            if files.count == model.inputs.count, before > 0, after > 0, after < before {
                let percent = Int((Double(before - after) / Double(before) * 100).rounded())
                parts.append("\(FileInfo.formatted(before - after)) smaller (\(percent)%)")
            }
        }
        let folders = Set(files.map { $0.deletingLastPathComponent() })
        if folders.count == 1, let folder = folders.first {
            parts.append("Saved in \(FileManager.default.displayName(atPath: folder.path))")
        } else if !files.isEmpty {
            parts.append("Saved next to the originals")
        }
        if files.isEmpty { parts.append("Your result is below") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(Theme.highlight)
                .symbolEffect(.bounce, value: model.results.count)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                    .monospacedDigit()
                    .lineLimit(2)
            }
            Spacer(minLength: Theme.Space.s)
            if !files.isEmpty {
                Button(files.count == 1 ? "Show in Finder" : "Show All in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(files)
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
        .padding(Theme.Space.m)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(Theme.highlight.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }
}

/// A quiet line under a step that says what will happen there.
struct StepHint: View {
    var symbol: String? = nil
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.secondaryInk)
        .padding(.leading, 30) // line up with the step title, past the badge
    }
}

/// One result: a preview you can drag out, what happened, and where it is.
struct ResultRow: View {
    let result: JobResult
    var showsFinderLink = true

    /// The detail line, without the file name when the title above already shows it.
    private var detailText: String {
        guard result.files.count == 1 else { return result.detail }
        let prefix = result.files[0].lastPathComponent + " · "
        return result.detail.hasPrefix(prefix) ? String(result.detail.dropFirst(prefix.count)) : result.detail
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            if let first = result.files.first {
                FileThumbnail(url: first, side: 44)
                    .onDrag { NSItemProvider(contentsOf: first) ?? NSItemProvider() }
                    .help("Drag to share")
            } else {
                Image(systemName: result.isError ? "exclamationmark.triangle" : "checkmark.circle")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(result.isError ? Theme.warning : Theme.highlight)
                    .frame(width: 44, height: 44)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: result.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(result.isError ? Theme.warning : Theme.highlight)
                    Text(result.files.count == 1 ? result.files[0].lastPathComponent : result.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text(detailText)
                    .font(.system(size: 12))
                    .foregroundStyle(result.isError ? Theme.warning : Theme.secondaryInk)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.s)
            if showsFinderLink && !result.files.isEmpty {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(result.files) }
                    .buttonStyle(TextLinkStyle())
                    .font(.system(size: 12))
            }
        }
        .padding(.vertical, 10)
        .contextMenu {
            if let first = result.files.first {
                Button("Open") { NSWorkspace.shared.open(first) }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(result.files) }
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects(result.files.map { $0 as NSURL })
                }
                Divider()
                Button("Move to Bin") { NSWorkspace.shared.recycle(result.files, completionHandler: nil) }
            } else if !result.isError {
                Button("Copy Text") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(result.detail, forType: .string)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
