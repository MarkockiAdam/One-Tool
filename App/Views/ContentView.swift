import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage(PrefKey.appearance) private var appearance = AppearanceChoice.system.rawValue
    /// The sidebar is always shown: it is how people find every tool.
    @State private var columns = NavigationSplitViewVisibility.all
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            SidebarView()
                .toolbar(removing: .sidebarToggle)
                // Without this the sidebar refuses to shrink, the window content grows taller than the window,
                // and the bottom bar and sidebar footer are cut off.
                .frame(minHeight: 0, maxHeight: .infinity)
                // A fixed width, so the sidebar can't be dragged wider or narrower.
                .navigationSplitViewColumnWidth(min: 270, ideal: 270, max: 270)
        } detail: {
            Group {
                switch appState.selection {
                case .tool(let tool):
                    ToolDetailView(tool: tool)
                        .id(tool) // fresh state for each tool
                case .home, .none:
                    HomeView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas)
        }
        .onChange(of: columns) { _, value in
            // Dragging the divider shut (or any other path) springs the sidebar back.
            if value != .all { columns = .all }
        }
        .tint(Theme.control)
        .sheet(isPresented: $appState.showPalette) {
            CommandPalette()
                .environmentObject(appState)
        }
        .sheet(isPresented: $appState.showWelcome) {
            WelcomeView()
                .environmentObject(ScreenshotService.shared)
        }
        .onAppear {
            (AppearanceChoice(rawValue: appearance) ?? .system).apply()
            // "Open in One Tool" on the Drop Shelf hands its files to Home, reopening the window if needed.
            DropShelfController.shared.openInApp = { [appState, openWindow] files in
                appState.openHome(with: files)
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        .onChange(of: appearance) { _, value in (AppearanceChoice(rawValue: value) ?? .system).apply() }
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage(PrefKey.collapsedCategories) private var collapsedRaw = ""
    @AppStorage(PrefKey.appearance) private var appearance = AppearanceChoice.system.rawValue

    private var collapsed: Set<String> {
        Set(collapsedRaw.split(separator: ",").map(String.init))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            FindToolButton { appState.showPalette = true }
                .padding(.horizontal, 12)
                .padding(.bottom, Theme.Space.s)
            ScrollViewReader { proxy in
            List(selection: $appState.selection) {
                Label {
                    Text("Home")
                } icon: {
                    Image(systemName: "house").foregroundStyle(.secondary)
                }
                .tag(SidebarItem.home)

                if !appState.favourites.isEmpty {
                    Section("Favourites") {
                        ForEach(appState.favourites) { tool in
                            ToolSidebarRow(tool: tool)
                        }
                    }
                }

                ForEach(ToolCategory.allCases) { category in
                    Section(isExpanded: isExpanded(category)) {
                        // A favourite moves up to Favourites (like a pinned note), so it is never listed twice.
                        ForEach(category.tools.filter { !appState.isFavourite($0) }) { tool in
                            ToolSidebarRow(tool: tool)
                        }
                    } header: {
                        HStack {
                            Text(category.title)
                            Spacer()
                            // The count only matters when the group is folded away.
                            if collapsed.contains(category.rawValue) {
                                Text("\(category.tools.count)")
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondaryInk)
                                    .padding(.trailing, Theme.Space.s)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            // Keep the open tool in view when it was opened from Home or ⌘K.
            .onAppear { reveal(appState.selection, with: proxy) }
            .onChange(of: appState.selection) { _, item in reveal(item, with: proxy) }
            }
            Hairline()
            footer
        }
        .background(Theme.panel)
    }

    private var header: some View {
        HStack(spacing: Theme.Space.s) {
            AppMark(size: 24)
            Text("One Tool")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, Theme.Space.xs)
        .padding(.bottom, Theme.Space.m)
        .accessibilityElement(children: .combine)
    }

    /// The privacy promise, then Appearance, Feedback and Settings as quiet icon buttons.
    private var footer: some View {
        HStack(spacing: Theme.Space.m) {
            Label("Nothing is uploaded", systemImage: "lock.shield")
                .font(.system(size: 11))
                .lineLimit(1)
                .help("Every tool runs on this Mac. Files are never uploaded.")
            Spacer(minLength: 0)
            Menu {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearanceChoice.allCases) { choice in
                        Label(choice.title, systemImage: choice.symbol).tag(choice.rawValue)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: (AppearanceChoice(rawValue: appearance) ?? .system).symbol)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(Theme.secondaryInk)
            .help("Appearance: Match System, Light or Dark")
            .accessibilityLabel("Appearance")
            Link(destination: WebLink.feedback) {
                Image(systemName: "bubble.left")
            }
            .buttonStyle(.borderless)
            .tint(Theme.secondaryInk)
            .help("Give feedback or ask for a tool. Opens in your browser.")
            .accessibilityLabel("Give feedback")
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
        }
        .foregroundStyle(Theme.secondaryInk)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func reveal(_ item: SidebarItem?, with proxy: ScrollViewProxy) {
        guard case .tool(let tool)? = item else { return }
        // Unfold its group first, so there is a row to scroll to.
        if !appState.isFavourite(tool), collapsed.contains(tool.category.rawValue) {
            isExpanded(tool.category).wrappedValue = true
        }
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(SidebarItem.tool(tool)) }
        }
    }

    private func isExpanded(_ category: ToolCategory) -> Binding<Bool> {
        Binding(
            get: { !collapsed.contains(category.rawValue) },
            set: { expanded in
                var set = collapsed
                if expanded { set.remove(category.rawValue) } else { set.insert(category.rawValue) }
                collapsedRaw = set.sorted().joined(separator: ",")
            }
        )
    }
}

private struct ToolSidebarRow: View {
    let tool: ToolID
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Label {
            Text(tool.title)
        } icon: {
            Image(systemName: tool.symbol).foregroundStyle(.secondary)
        }
        .tag(SidebarItem.tool(tool))
        .id(SidebarItem.tool(tool))
        .contextMenu {
            Button(appState.isFavourite(tool) ? "Remove from Favourites" : "Add to Favourites") {
                appState.toggleFavourite(tool)
            }
        }
    }
}

/// Looks like a search field; opens the command palette (one way to search, everywhere).
struct FindToolButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                Text("Find a tool")
                Spacer()
                Text("⌘K").font(.system(size: 11))
            }
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondaryInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.well))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Find a tool")
        .accessibilityHint("Opens search. Shortcut: Command K.")
    }
}

/// The app's mark, matching the app icon: four tiles on ink green, the top-left one lit.
/// The icon itself is drawn by scripts/make-icon.swift.
struct AppMark: View {
    var size: CGFloat = 22

    private static let ink = Color(nsColor: .fromHex(0x2E4039))
    private static let paper = Color(nsColor: .fromHex(0xF4F1EA))
    private static let lit = Color(nsColor: .fromHex(0x86C2A8))

    var body: some View {
        let tile = size * 0.28
        let gap = size * 0.063
        VStack(spacing: gap) {
            HStack(spacing: gap) {
                tileView(tile, Self.lit)
                tileView(tile, Self.paper)
            }
            HStack(spacing: gap) {
                tileView(tile, Self.paper)
                tileView(tile, Self.paper)
            }
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous).fill(Self.ink))
        .accessibilityHidden(true)
    }

    private func tileView(_ side: CGFloat, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: side * 0.27, style: .continuous)
            .fill(color)
            .frame(width: side, height: side)
    }
}

// MARK: - Tool routing

struct ToolDetailView: View {
    let tool: ToolID

    var body: some View {
        switch tool {
        case .screenshotLibrary: ScreenshotLibraryView()
        case .markup: MarkupView()
        case .screenshotFrame: ScreenshotFrameView()
        case .removeBackground: RemoveBackgroundView()
        case .removePhotoInfo: RemovePhotoInfoView()
        case .imageRotate: RotateImagesView()
        case .blurFaces: BlurFacesView()
        case .imageWatermark: WatermarkImagesView()
        case .imagesToGIF: ImagesToGIFView()
        case .imageJoin: JoinImagesView()
        case .pdfOrganize: PDFOrganizeView()
        case .pdfSign: PDFSignView()
        case .pdfRedact: PDFRedactView()
        case .batchRename: BatchRenameView()
        case .findDuplicates: FindDuplicatesView()
        case .copyText: CopyTextView()
        case .cleanDesktop: CleanDesktopView()
        case .imageCompress: ImageToolView(mode: .compress)
        case .imageConvert: ImageToolView(mode: .convert)
        case .imageResize: ImageToolView(mode: .resize)
        case .imageCrop: ImageCropView()
        case .pdfMerge: PDFCombineView(tool: .pdfMerge)
        case .imagesToPDF: PDFCombineView(tool: .imagesToPDF)
        case .pdfSplit: PDFSplitView()
        case .pdfCompress: PDFCompressView()
        case .pdfToImages: PDFToImagesView()
        case .videoCompress: VideoCompressView()
        case .extractAudio: ExtractAudioView()
        case .transcribe: TranscribeView()
        case .downloadVideo: DownloadVideoView()
        case .zip: ZipView()
        case .unzip: UnzipView()
        case .splitFile: SplitFileView()
        case .joinFiles: JoinFilesView()
        case .pdfToText: PDFToTextView()
        case .pdfStamp: PDFStampView()
        case .pdfRotate: PDFRotateView()
        case .pdfProtect: PDFPasswordView(tool: .pdfProtect)
        case .pdfUnlock: PDFPasswordView(tool: .pdfUnlock)
        case .trimMedia: TrimMediaView()
        case .videoToGIF: VideoToGIFView()
        case .fitToSize: FitToSizeView()
        case .qrMake: QRMakeView()
        case .qrRead: QRReadView()
        case .checksum: ChecksumView()
        }
    }
}
