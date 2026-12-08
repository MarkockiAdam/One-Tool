import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appState: AppState
    @State private var searchText = ""

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $appState.selection, searchText: searchText)
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 300)
        } detail: {
            switch appState.selection {
            case .tool(let tool):
                ToolDetailView(tool: tool)
                    .id(tool) // fresh state for each tool
            case .home, .none:
                HomeView()
            }
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search tools")
    }
}

struct SidebarView: View {
    @Binding var selection: SidebarItem?
    let searchText: String

    var body: some View {
        List(selection: $selection) {
            if searchText.isEmpty {
                Label("All Tools", systemImage: "square.grid.2x2")
                    .tag(SidebarItem.home)
            }
            ForEach(ToolCategory.allCases) { category in
                let tools = category.tools.filter { $0.matches(searchText) }
                if !tools.isEmpty {
                    Section(category.title) {
                        ForEach(tools) { tool in
                            Label {
                                Text(tool.title)
                            } icon: {
                                Image(systemName: tool.symbol).foregroundStyle(category.color)
                            }
                            .tag(SidebarItem.tool(tool))
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if !searchText.isEmpty && ToolID.allCases.allSatisfy({ !$0.matches(searchText) }) {
                ContentUnavailableView.search(text: searchText)
            }
        }
    }
}

struct ToolDetailView: View {
    let tool: ToolID

    var body: some View {
        switch tool {
        case .screenshotLibrary: ScreenshotLibraryView()
        case .markup: MarkupView()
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
