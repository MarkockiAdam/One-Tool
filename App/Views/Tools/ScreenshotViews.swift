import AppKit
import OneToolKit
import SwiftUI

// MARK: - Thumbnails

private struct PreviewBox: @unchecked Sendable {
    let image: CGImage
}

private enum ThumbnailCache {
    static let cache = NSCache<NSString, NSImage>()
}

struct ThumbnailView: View {
    let url: URL
    var maxPixelSize = 480
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            Color.primary.opacity(0.05)
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: url) {
            let key = "\(url.path)#\(maxPixelSize)" as NSString
            if let cached = ThumbnailCache.cache.object(forKey: key) {
                image = cached
                return
            }
            let size = maxPixelSize
            let box = await Task.detached(priority: .utility) { () -> PreviewBox? in
                ImageProcessor.previewImage(at: url, maxPixelSize: size).map(PreviewBox.init)
            }.value
            guard let cg = box?.image else { return }
            let loaded = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            ThumbnailCache.cache.setObject(loaded, forKey: key)
            image = loaded
        }
    }
}

// MARK: - Library

struct ScreenshotLibraryView: View {
    @EnvironmentObject private var screenshots: ScreenshotService
    @EnvironmentObject private var appState: AppState
    @State private var query = ""
    @State private var showSettings = false

    private var results: [ScreenshotRecord] { ScreenshotSearch.filter(screenshots.records, query: query) }

    var body: some View {
        ToolPage(maxWidth: 1100) {
                ToolHeader(tool: .screenshotLibrary)
                toolbar
                if showSettings { settings }
                if let message = screenshots.message {
                    Label(message, systemImage: "info.circle").foregroundStyle(.secondary)
                }
                if screenshots.records.isEmpty {
                    emptyState
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Theme.Space.m)], spacing: Theme.Space.m) {
                        ForEach(results) { record in
                            ScreenshotCard(record: record, query: query)
                        }
                    }
                }
        } bar: {
            EmptyView()
        }
        .navigationTitle("Screenshot Library")
        .onAppear {
            screenshots.start()
            if appState.takeAutoRun() {
                Task { await screenshots.scanAndNameAll() }
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondaryInk)
                TextField("Search words inside your screenshots", text: $query)
                    .textFieldStyle(.plain)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.secondaryInk)
                        .accessibilityLabel("Clear search")
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.well))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))

            Menu {
                Button("Capture Area") { screenshots.capture(.area) }
                Button("Capture Window") { screenshots.capture(.window) }
                Button("Capture Full Screen") { screenshots.capture(.screen) }
            } label: {
                Label("Capture", systemImage: "camera.viewfinder")
            }
            .fixedSize()
            .tint(Theme.ink)

            if screenshots.unnamedCount > 0 {
                Button("Name All (\(screenshots.unnamedCount))") { screenshots.nameAll() }
                    .buttonStyle(QuietButtonStyle())
                    .help("Give every screenshot a name based on what’s in it")
            }
            Button { showSettings.toggle() } label: { Image(systemName: showSettings ? "gearshape.fill" : "gearshape") }
                .buttonStyle(QuietButtonStyle())
                .help("Screenshot settings")
                .accessibilityLabel("Screenshot settings")
            if screenshots.isWorking {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeading(title: "Settings")
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Name new screenshots automatically", isOn: $screenshots.autoName)
                Toggle("Use Apple Intelligence for smarter names", isOn: $screenshots.useSmartNames)
                    .disabled(!screenshots.smartNamesAvailable)
                if !screenshots.smartNamesAvailable {
                    Text("Apple Intelligence isn’t available on this Mac, so names come from the text on screen.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Toggle("Move new screenshots to Pictures › Screenshots (keeps the Desktop clean)", isOn: $screenshots.autoTidy)
                Toggle("Open One Tool at login", isOn: Binding(get: { screenshots.launchAtLogin },
                                                              set: { screenshots.launchAtLogin = $0 }))
                Text("Watching: \(screenshots.folder.path). Everything — reading, naming, searching — happens on this Mac.")
                    .font(.callout).foregroundStyle(Theme.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "camera.viewfinder").font(.system(size: 34, weight: .light)).foregroundStyle(Theme.secondaryInk)
            Text("No screenshots yet").font(.system(size: 17)).foregroundStyle(Theme.ink)
            Text("Take one with ⇧⌘4 or the Capture button. One Tool reads it, names it and makes it searchable.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

private struct ScreenshotCard: View {
    let record: ScreenshotRecord
    let query: String
    @EnvironmentObject private var screenshots: ScreenshotService
    @EnvironmentObject private var appState: AppState
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ThumbnailView(url: record.url)
                .frame(height: 130)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(record.url.deletingPathExtension().lastPathComponent)
                .font(.callout.weight(.medium))
                .lineLimit(2, reservesSpace: true)
            if let snippet {
                Text(snippet).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text(record.created, format: .dateTime.day().month().hour().minute())
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(isHovered ? 0.08 : 0.04)))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(record.url) }
        .help(record.name)
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(record.url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([record.url]) }
            Divider()
            Button("Copy Image") { screenshots.copyImage(record) }
            Button("Copy Text") { screenshots.copyText(record) }
            Button("Mark Up & Redact…") { appState.open(.markup, with: [record.url]) }
            if !record.renamed, let title = record.title {
                Button("Rename to “\(title)”") { screenshots.rename(record) }
            }
            Divider()
            Button("Move to Trash", role: .destructive) { screenshots.moveToTrash(record) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(record.title ?? record.name)
    }

    /// The line of text that matched the search, so you can see why it was found.
    private var snippet: String? {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard let first = words.first else { return nil }
        return record.text.split(separator: "\n").first { $0.lowercased().contains(first) }.map(String.init)
    }
}

// MARK: - Mark Up & Redact

struct MarkupView: View {
    enum Tool: String, CaseIterable, Identifiable {
        case arrow = "Arrow", box = "Box", highlight = "Highlight", text = "Text", redact = "Redact"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .arrow: return "arrow.up.right"
            case .box: return "rectangle"
            case .highlight: return "highlighter"
            case .text: return "textformat"
            case .redact: return "eye.slash"
            }
        }
    }

    @EnvironmentObject private var appState: AppState
    @StateObject private var model = FileJobModel(policy: ToolID.markup.inputPolicy)
    @State private var base: CGImage?
    @State private var annotations: [Annotation] = []
    @State private var tool: Tool = .arrow
    @State private var color: RGBAColor = .red
    @State private var redactionStyle: RedactionStyle = .block
    @State private var textDraft = "Look here"
    @State private var detectionMessage: String?
    @State private var isDetecting = false

    private let palette: [RGBAColor] = [.red, .yellow, .green, .blue, .black, .white]

    var body: some View {
        ToolScaffold(tool: .markup, model: model, actionTitle: "Save Copy", canRun: base != nil, allowsAutoRun: false) {
            toolbar
            if let base {
                MarkupCanvas(base: base, annotations: $annotations, makeAnnotation: makeAnnotation)
                    .frame(height: 440)
                    .frame(maxWidth: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
            HStack {
                Button { findSensitiveInfo() } label: {
                    Label("Find Sensitive Info", systemImage: "eye.trianglebadge.exclamationmark")
                }
                .disabled(isDetecting || base == nil)
                if isDetecting { ProgressView().controlSize(.small) }
                if let detectionMessage { Text(detectionMessage).foregroundStyle(.secondary) }
                Spacer()
                Button("Undo") { _ = annotations.popLast() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(annotations.isEmpty)
                Button("Clear") { annotations = [] }
                    .disabled(annotations.isEmpty)
            }
            Text("Finds email addresses, phone and card numbers, IBANs, IP addresses and API keys. Check the result before sharing.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            save()
        }
        .onChange(of: model.inputs, initial: true) { loadImage() }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Picker("Tool", selection: $tool) {
                ForEach(Tool.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            if tool == .redact {
                Picker("Style", selection: $redactionStyle) {
                    ForEach(RedactionStyle.allCases) { Text($0.displayName).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .tint(Theme.ink) // menu text in ink, not the accent green
            } else {
                HStack(spacing: 6) {
                    ForEach(palette, id: \.self) { swatch in
                        Circle()
                            .fill(Color(cgColor: swatch.cgColor))
                            .overlay(Circle().strokeBorder(Color.primary.opacity(swatch == color ? 0.9 : 0.2), lineWidth: swatch == color ? 2.5 : 1))
                            .frame(width: 20, height: 20)
                            .onTapGesture { color = swatch }
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
            if tool == .text {
                TextField("Text", text: $textDraft)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
            }
        }
    }

    private func makeAnnotation(start: CGPoint, end: CGPoint) -> Annotation {
        switch tool {
        case .arrow: return Annotation(kind: .arrow, start: start, end: end, color: color)
        case .box: return Annotation(kind: .rectangle, start: start, end: end, color: color)
        case .highlight: return Annotation(kind: .highlight, start: start, end: end, color: color == .red ? .yellow : color)
        case .text: return Annotation(kind: .text(textDraft.isEmpty ? "Text" : textDraft), start: end, end: end, color: color)
        case .redact: return Annotation(kind: .redact(redactionStyle), start: start, end: end, color: .black)
        }
    }

    private func loadImage() {
        annotations = []
        detectionMessage = nil
        guard let url = model.inputs.first else {
            base = nil
            return
        }
        Task {
            let box = await Task.detached(priority: .userInitiated) { () -> PreviewBox? in
                ImageProcessor.previewImage(at: url, maxPixelSize: 1400).map(PreviewBox.init)
            }.value
            base = box?.image
            if appState.isAutomated, base != nil {
                // Automated UI test: redact, then save.
                await detect()
                save()
            }
        }
    }

    private func findSensitiveInfo() {
        Task { await detect() }
    }

    private func detect() async {
        guard let url = model.inputs.first else { return }
        isDetecting = true
        defer { isDetecting = false }
        let style = redactionStyle
        let matches = (try? await Task.detached(priority: .userInitiated) { try SensitiveDataDetector.detect(in: url) }.value) ?? []
        annotations += matches.map {
            Annotation(kind: .redact(style), start: $0.box.origin, end: CGPoint(x: $0.box.maxX, y: $0.box.maxY), color: .black)
        }
        if matches.isEmpty {
            detectionMessage = "No sensitive info found."
        } else {
            let counts = Dictionary(grouping: matches, by: \.kind).map { "\($0.value.count) \($0.key.displayName.lowercased())" }
            detectionMessage = "Hidden: " + counts.sorted().joined(separator: ", ")
        }
    }

    private func save() {
        let marks = annotations
        model.runEach { url, folder, _ in
            let output = try AnnotationRenderer.export(url, annotations: marks, outputFolder: folder)
            return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(marks.count) mark\(marks.count == 1 ? "" : "s")")
        }
    }
}

/// Live, exact preview: annotations are rendered with the same code that saves the file.
private struct MarkupCanvas: View {
    let base: CGImage
    @Binding var annotations: [Annotation]
    let makeAnnotation: (CGPoint, CGPoint) -> Annotation
    @State private var draft: Annotation?

    var body: some View {
        GeometryReader { geometry in
            let fitted = fittedSize(in: geometry.size)
            let shown = draft.map { annotations + [$0] } ?? annotations
            let rendered = AnnotationRenderer.render(base, annotations: shown) ?? base
            Image(decorative: rendered, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: fitted.width, height: fitted.height)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.15)))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let start = normalized(value.startLocation, in: fitted)
                            let end = normalized(value.location, in: fitted)
                            var next = makeAnnotation(start, end)
                            if let draft { next.id = draft.id }
                            draft = next
                        }
                        .onEnded { _ in
                            if let draft, isUseful(draft) { annotations.append(draft) }
                            draft = nil
                        }
                )
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }

    private func isUseful(_ annotation: Annotation) -> Bool {
        if case .text = annotation.kind { return true }
        return annotation.rect.width > 0.005 || annotation.rect.height > 0.005
    }

    private func normalized(_ point: CGPoint, in size: CGSize) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGPoint(x: min(max(point.x / size.width, 0), 1), y: min(max(point.y / size.height, 0), 1))
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        let width = CGFloat(base.width), height = CGFloat(base.height)
        guard width > 0, height > 0, available.width > 0, available.height > 0 else { return .zero }
        let scale = min(available.width / width, available.height / height)
        return CGSize(width: width * scale, height: height * scale)
    }
}

// MARK: - Copy Text

struct CopyTextView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.copyText.inputPolicy)
    @State private var copiedNotice: String?

    var body: some View {
        ToolScaffold(tool: .copyText, model: model, actionTitle: "Read Text") {
            Text("Text is recognised on this Mac in many languages. When it’s done, all the text is copied to your clipboard.")
                .foregroundStyle(.secondary)
            if let copiedNotice {
                Label(copiedNotice, systemImage: "doc.on.clipboard").foregroundStyle(Theme.highlight)
            }
        } run: {
            copiedNotice = nil
            model.runEach(concurrency: 2) { url, _, _ in
                let text = TextRecognizer.plainText(try TextRecognizer.recognize(url: url))
                return JobOutput(files: [], detail: text.isEmpty ? "No text found." : text)
            }
        }
        .onChange(of: model.isRunning) { _, running in
            guard !running else { return }
            let texts = model.results.filter { !$0.isError && $0.detail != "No text found." }.map(\.detail)
            guard !texts.isEmpty else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(texts.joined(separator: "\n\n"), forType: .string)
            copiedNotice = "Copied to clipboard — paste anywhere with ⌘V."
        }
    }
}

// MARK: - Clean Up Desktop

struct CleanDesktopView: View {
    @EnvironmentObject private var screenshots: ScreenshotService
    @State private var waiting: [URL] = []

    var body: some View {
        ToolPage {
            ToolHeader(tool: .cleanDesktop)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeading(title: waiting.isEmpty
                               ? "Nothing to tidy in \(screenshots.folder.lastPathComponent)"
                               : "\(waiting.count) screenshot\(waiting.count == 1 ? "" : "s") in \(screenshots.folder.lastPathComponent)")
                if waiting.isEmpty {
                    Label("Your Desktop has no screenshots. Nice and tidy.", systemImage: "checkmark.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryInk)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Theme.Space.m)], spacing: Theme.Space.m) {
                        ForEach(waiting.prefix(12), id: \.self) { url in
                            ThumbnailView(url: url, maxPixelSize: 240)
                                .frame(height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
                                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
                        }
                    }
                }
                Text("They move to Pictures › Screenshots, in a folder for each month (like 2026-12). Nothing is deleted, and you can undo.")
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if let message = screenshots.message {
                    Label(message, systemImage: "checkmark.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.highlight)
                }
                if !screenshots.lastCleanup.isEmpty {
                    Button("Show Moved Screenshots in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting(screenshots.lastCleanup.map { URL(fileURLWithPath: $0.to) })
                    }
                    .buttonStyle(TextLinkStyle())
                    .font(.system(size: 13))
                }
            }
            Label("Tip: in Screenshot Library settings, turn on “Move new screenshots to Pictures › Screenshots” and your Desktop stays clean by itself.",
                  systemImage: "lightbulb")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        } bar: {
            BottomBar {
                Text(waiting.isEmpty ? "Nothing to move." : "\(waiting.count) to move. Nothing is deleted.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                Spacer()
                if !screenshots.lastCleanup.isEmpty {
                    Button("Undo") {
                        screenshots.undoCleanup()
                        refresh()
                    }
                    .buttonStyle(QuietButtonStyle())
                }
                Button("Tidy Up") {
                    screenshots.cleanUpDesktop()
                    refresh()
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(waiting.isEmpty)
            }
        }
        .navigationTitle("Clean Up Desktop")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        waiting = ScreenshotFolder.screenshots(in: screenshots.folder)
    }
}

// MARK: - Menu bar

struct MenuBarContent: View {
    @EnvironmentObject private var screenshots: ScreenshotService
    @EnvironmentObject private var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Capture Area") { screenshots.capture(.area) }
        Button("Capture Window") { screenshots.capture(.window) }
        Button("Capture Full Screen") { screenshots.capture(.screen) }
        Divider()
        if !screenshots.recent.isEmpty {
            Section("Recent") {
                ForEach(screenshots.recent) { record in
                    Button(record.url.deletingPathExtension().lastPathComponent) { NSWorkspace.shared.open(record.url) }
                }
            }
            Divider()
        }
        Button("Show Drop Shelf") { DropShelfController.shared.show() }
        Divider()
        Button("Screenshot Library…") { show(.screenshotLibrary) }
        Button("Clean Up Desktop…") { show(.cleanDesktop) }
        Button("Open One Tool") { show(nil) }
        Divider()
        Button("Quit One Tool") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func show(_ tool: ToolID?) {
        if let tool { appState.open(tool) } else { appState.selection = .home }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
