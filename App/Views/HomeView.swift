import AppKit
import OneToolKit
import SwiftUI

/// "What do you need to do?" Drop files, then click the result you want.
struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject private var recents = RecentResults.shared
    @StateObject private var quick = FileJobModel(policy: InputPolicy(types: [.item], acceptsFolders: true,
                                                                      expandsFolders: false, hint: "Drop files here"))
    @State private var isTargeted = false
    @State private var activeAction: QuickAction?
    @State private var clipboardNotice: String?

    private var files: [URL] { quick.inputs }
    private var actions: [QuickAction] { QuickAction.suggestions(for: files) }

    /// Full tools that can take these files, for more control.
    private var moreTools: [ToolID] {
        guard !files.isEmpty else { return [] }
        let shown = Set(actions.map { $0.fineTuneTool(for: files) })
        return ToolID.allCases.filter { tool in
            guard tool.acceptsDroppedFiles, !shown.contains(tool) else { return false }
            let policy = tool.inputPolicy
            let accepted = policy.collect(files).accepted
            return accepted.count == files.count && (policy.allowsMultiple || files.count == 1)
        }
    }

    /// Where you are in Add → Pick → Get.
    private var currentStep: Int {
        if files.isEmpty { return 0 }
        return quick.isRunning || !quick.results.isEmpty ? 2 : 1
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xxl) {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    PageTitle(eyebrowSymbol: "lock.shield", eyebrow: "Private · everything runs on your Mac",
                              title: "What do you need to do?",
                              subtitle: "Drop files below and pick what you want. Nothing is uploaded.")
                    StepTrail(steps: ["Add a file", "Pick what you want", "Get your new file"], current: currentStep)
                }
                stage
                if !recents.files.isEmpty { recentSection }
                popularSection
                MetaRow(items: [
                    MetaItem(label: "Tools", value: "\(ToolID.allCases.count)"),
                    MetaItem(label: "Space saved", value: recents.savedBytes > 0 ? FileInfo.formatted(recents.savedBytes) : "—"),
                    MetaItem(label: "Files uploaded", value: "None"),
                ])
            }
            .padding(.horizontal, Theme.Space.xxl)
            .padding(.vertical, Theme.Space.xl)
            .frame(maxWidth: Theme.contentWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.canvas)
        .navigationTitle("Home")
        .onAppear { prepare() }
        .onChange(of: appState.homeFilesToken) {
            let handed = appState.takePendingFiles()
            guard !handed.isEmpty, !quick.isRunning else { return }
            quick.clear()
            quick.add(handed)
            activeAction = nil
            clipboardNotice = nil
        }
        .onChange(of: quick.isRunning) { _, running in
            if !running { finished() }
        }
    }

    // MARK: The drop stage

    private var stage: some View {
        DropWell(isTargeted: isTargeted, dashed: files.isEmpty,
                 onChoose: files.isEmpty ? { quick.chooseFiles() } : nil) {
            if files.isEmpty {
                VStack(spacing: Theme.Space.m) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(Theme.secondaryInk)
                    Text("Drop files here")
                        .font(.system(size: 17))
                        .foregroundStyle(Theme.ink)
                    Text("or click anywhere to choose. Any kind of file works.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryInk)
                    Button("Choose Files…") { quick.chooseFiles() }
                        .buttonStyle(QuietButtonStyle())
                        .keyboardShortcut("o", modifiers: .command)
                        .padding(.top, Theme.Space.xs)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    fileStrip
                    if quick.isRunning || !quick.results.isEmpty {
                        runState
                    } else {
                        actionGrid
                    }
                    let more = moreTools
                    if !more.isEmpty && !quick.isRunning {
                        moreToolsRow(more)
                    }
                }
                .padding(Theme.Space.l)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            FileDrop.load(providers) { urls in
                guard !urls.isEmpty, !quick.isRunning else { return }
                quick.clear()
                quick.add(urls)
                activeAction = nil
                clipboardNotice = nil
            }
            return true
        }
    }

    private var fileStrip: some View {
        HStack(spacing: Theme.Space.m) {
            HStack(spacing: -18) {
                ForEach(Array(files.prefix(4).enumerated()), id: \.element) { index, url in
                    FileThumbnail(url: url, side: 52)
                        .zIndex(Double(4 - index))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(files.count == 1 ? files[0].lastPathComponent : "\(files.count) files")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(FileInfo.formatted(quick.totalInputBytes))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                    .monospacedDigit()
            }
            Spacer()
            Button("Start Over") {
                quick.clear()
                activeAction = nil
                clipboardNotice = nil
            }
            .buttonStyle(TextLinkStyle())
            .disabled(quick.isRunning)
        }
    }

    private var actionGrid: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(actions.isEmpty ? "One Tool can’t do anything with these yet." : "Pick the result you want")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryInk)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: Theme.Space.s)], alignment: .leading,
                      spacing: Theme.Space.s) {
                ForEach(Array(actions.enumerated()), id: \.element) { index, action in
                    QuickActionTile(action: action, isFirst: index == 0, number: index < 9 ? index + 1 : nil) { start(action) }
                }
            }
        }
    }

    private var runState: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if quick.isRunning {
                HStack(spacing: Theme.Space.m) {
                    Text(activeAction?.title ?? "Working")
                        .font(.system(size: 13, weight: .medium))
                    ProgressView(value: quick.progress)
                        .frame(maxWidth: 260)
                    Button("Stop") { quick.cancel() }
                        .buttonStyle(TextLinkStyle())
                }
            }
            if !quick.results.isEmpty {
                ResultsView(model: quick)
            }
            if let clipboardNotice {
                Label(clipboardNotice, systemImage: "doc.on.clipboard")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.highlight)
            }
            if !quick.isRunning {
                HStack(spacing: Theme.Space.s) {
                    Button("Do Something Else with These") {
                        quick.clearResults()
                        activeAction = nil
                        clipboardNotice = nil
                    }
                    .buttonStyle(QuietButtonStyle())
                    if let tool = activeAction?.fineTuneTool(for: files) {
                        Button("Fine-tune in \(tool.title)") { appState.open(tool, with: files) }
                            .buttonStyle(TextLinkStyle())
                    }
                }
            }
        }
    }

    private func moreToolsRow(_ tools: [ToolID]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text("More tools for \(files.count == 1 ? "this file" : "these files")")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryInk)
            FlowLayout(spacing: 6) {
                ForEach(tools.prefix(9)) { tool in
                    Button {
                        appState.open(tool, with: files)
                    } label: {
                        Label(tool.title, systemImage: tool.symbol)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .buttonStyle(QuietButtonStyle())
                }
            }
        }
    }

    // MARK: Recent and popular

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeading(title: "Recent results", trailing: AnyView(
                Button("Clear") { recents.clear() }
                    .buttonStyle(TextLinkStyle())
                    .font(.system(size: 12))
            ))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Theme.Space.m) {
                    ForEach(recents.files, id: \.self) { url in
                        RecentTile(url: url)
                    }
                }
                .padding(.vertical, 2)
            }
            Text("Drag a result into Mail, Messages or a website to send it.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryInk)
        }
    }

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeading(title: "Popular tools")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.l), GridItem(.flexible())],
                      alignment: .leading, spacing: 2) {
                ForEach(ToolID.popular) { tool in
                    ToolRow(tool: tool) { appState.open(tool) }
                }
            }
            Text("All \(ToolID.allCases.count) tools are in the sidebar. Press ⌘K to find one by name.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryInk)
        }
    }

    // MARK: Running

    private func prepare() {
        recents.prune()
        // Files handed over by the automated UI test (or by a future "Open With").
        let pending = appState.takePendingFiles()
        if !pending.isEmpty { quick.add(pending) }
        if let action = appState.takeQuickAction(), appState.takeAutoRun(), !files.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { start(action) }
        }
    }

    private func start(_ action: QuickAction) {
        guard !quick.isRunning, !files.isEmpty else { return }
        activeAction = action
        clipboardNotice = nil
        if action.combinesFiles {
            quick.runAll(title: action.title, action.allWork)
        } else {
            quick.runEach(concurrency: 2, action.eachWork)
        }
    }

    private func finished() {
        guard let action = activeAction, !quick.results.isEmpty else { return }
        quick.finishUp(countsSavings: action.countsSavings, isAutomated: appState.isAutomated)
        if action.copiesToClipboard {
            let texts = quick.results.filter { !$0.isError }.map(\.detail)
            if !texts.isEmpty {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(texts.joined(separator: "\n\n"), forType: .string)
                clipboardNotice = "The text is on your clipboard. Paste it anywhere with ⌘V."
            }
        }
    }
}

/// One big, clear outcome. The first (most likely) one is drawn as the primary choice.
private struct QuickActionTile: View {
    let action: QuickAction
    let isFirst: Bool
    /// ⌘1, ⌘2… runs this action from the keyboard.
    let number: Int?
    let run: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: run) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Image(systemName: action.symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(isFirst ? Theme.onAccent : Theme.ink)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(isFirst ? Theme.onAccent : Theme.ink)
                    Text(action.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(isFirst ? Theme.onAccent.opacity(0.8) : Theme.secondaryInk)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if let number {
                    Text("⌘\(number)")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(isFirst ? Theme.onAccent.opacity(0.8) : Theme.secondaryInk)
                }
            }
            .padding(Theme.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.tile)
                    .fill(isFirst ? Theme.accent : (isHovered ? Theme.surface : Theme.surface.opacity(0.6)))
            )
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile).strokeBorder(isFirst ? Color.clear : Theme.hairline))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(number.map { KeyboardShortcut(KeyEquivalent(Character(String($0))), modifiers: .command) })
        .onHover { isHovered = $0 }
        .accessibilityLabel(action.title)
        .accessibilityHint(action.subtitle)
    }
}

/// A recent result you can drag out, open or reveal.
private struct RecentTile: View {
    let url: URL

    var body: some View {
        VStack(spacing: 6) {
            FileThumbnail(url: url, side: 72)
                .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
            Text(url.lastPathComponent)
                .font(.system(size: 11))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 96)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Remove from Recents") { RecentResults.shared.remove(url) }
        }
        .help("Drag to share · double-click to open")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(url.lastPathComponent)
    }
}
