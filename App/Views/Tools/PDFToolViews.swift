import OneToolKit
import SwiftUI

/// Merge PDFs (+ images) or turn images into a PDF.
struct PDFCombineView: View {
    let tool: ToolID
    @StateObject private var model: FileJobModel
    @State private var fileName: String
    @State private var pageSize: PDFPageSize

    init(tool: ToolID) {
        self.tool = tool
        _model = StateObject(wrappedValue: FileJobModel(policy: tool.inputPolicy))
        _fileName = State(initialValue: tool == .imagesToPDF ? "Images" : "Merged")
        _pageSize = State(initialValue: tool == .imagesToPDF ? .a4 : .fitImage)
    }

    var body: some View {
        ToolScaffold(tool: tool, model: model, actionTitle: tool == .imagesToPDF ? "Create PDF" : "Merge",
                     canRun: tool == .imagesToPDF || model.inputs.count >= 1) {
            HStack {
                Text("File name")
                TextField("Name", text: $fileName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
                Text(".pdf").foregroundStyle(.secondary)
            }
            Picker(tool == .imagesToPDF ? "Page size" : "Page size for images", selection: $pageSize) {
                ForEach(PDFPageSize.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text("Use the arrows to change the order. Pages appear in the order shown above.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (trimmed.isEmpty ? "Merged" : trimmed).replacingOccurrences(of: "/", with: "-")
            let size = pageSize
            model.runAll(title: "\(name).pdf") { inputs, folder, _ in
                let directory = folder ?? inputs[0].deletingLastPathComponent()
                let output = OutputNaming.uniqueURL(in: directory, baseName: name, pathExtension: "pdf")
                try PDFTools.combine(inputs, pageSize: size, to: output)
                let pages = PDFTools.pageCount(of: output) ?? 0
                return JobOutput(files: [output],
                                 detail: "\(output.lastPathComponent) · \(pages) page\(pages == 1 ? "" : "s") · \(FileInfo.formatted(FileInfo.size(of: output)))")
            }
        }
    }
}

struct PDFSplitView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case everyPage = "Every page", chunks = "Every N pages", ranges = "Custom ranges", extract = "Extract to one PDF"
        var id: String { rawValue }
    }

    @StateObject private var model = FileJobModel(policy: ToolID.pdfSplit.inputPolicy)
    @State private var mode: Mode = .everyPage
    @State private var pagesPerFile = 2
    @State private var rangeText = ""
    @State private var firstPageCount: Int?

    private var needsRanges: Bool { mode == .ranges || mode == .extract }

    var body: some View {
        ToolScaffold(tool: .pdfSplit, model: model, actionTitle: mode == .extract ? "Extract" : "Split",
                     canRun: !needsRanges || !rangeText.trimmingCharacters(in: .whitespaces).isEmpty) {
            Picker("Split", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            switch mode {
            case .everyPage:
                Text("Each page becomes its own PDF, saved in a new folder.").foregroundStyle(.secondary)
            case .chunks:
                Stepper("\(pagesPerFile) pages per file", value: $pagesPerFile, in: 1...500)
                    .fixedSize()
            case .ranges, .extract:
                HStack {
                    Text("Pages")
                    TextField("e.g. 1-3, 5, 8-", text: $rangeText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 240)
                }
                Text(mode == .ranges ? "Each range becomes its own PDF. “8-” means page 8 to the end."
                                     : "All chosen pages go into one new PDF, in the order you type them.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let firstPageCount {
                Text("“\(model.inputs.first?.lastPathComponent ?? "")” has \(firstPageCount) page\(firstPageCount == 1 ? "" : "s").")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } run: {
            let mode = self.mode
            let n = pagesPerFile
            let text = rangeText
            model.runEach { url, folder, _ in
                if mode == .extract {
                    let output = try PDFTools.extractPages(url, pages: text, outputFolder: folder)
                    return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(PDFTools.pageCount(of: output) ?? 0) pages")
                }
                let splitMode: PDFSplitMode = mode == .everyPage ? .everyPage : (mode == .chunks ? .everyNPages(n) : .ranges(text))
                let outputs = try PDFTools.split(url, mode: splitMode, outputFolder: folder)
                return JobOutput(files: outputs, detail: "\(outputs.count) file\(outputs.count == 1 ? "" : "s") created")
            }
        }
        .onChange(of: model.inputs, initial: true) {
            firstPageCount = model.inputs.first.flatMap { PDFTools.pageCount(of: $0) }
        }
    }
}

struct PDFCompressView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.pdfCompress.inputPolicy)
    @State private var level: PDFCompressionLevel = .light

    var body: some View {
        ToolScaffold(tool: .pdfCompress, model: model, actionTitle: "Compress") {
            Picker("Strength", selection: $level) {
                ForEach(PDFCompressionLevel.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.radioGroup)
            Text("Start with Light. Use Strong for scans and photo-heavy PDFs that must fit an upload limit. If a file can’t get smaller, the original is kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let level = self.level
            model.runEach(concurrency: 2) { url, folder, _ in
                let result = try PDFTools.compress(url, level: level, outputFolder: folder)
                guard let output = result.output else {
                    return JobOutput(files: [], detail: "Already well compressed — original kept")
                }
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))")
            }
        }
    }
}

struct PDFToImagesView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.pdfToImages.inputPolicy)
    @State private var format: ImageFormat = .png
    @State private var dpi = 150.0

    var body: some View {
        ToolScaffold(tool: .pdfToImages, model: model, actionTitle: "Export Images") {
            Picker("Format", selection: $format) {
                Text("PNG — sharp text").tag(ImageFormat.png)
                Text("JPEG — smaller files").tag(ImageFormat.jpeg)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("Resolution", selection: $dpi) {
                Text("72 DPI — screen").tag(72.0)
                Text("150 DPI — standard").tag(150.0)
                Text("300 DPI — print").tag(300.0)
            }
            .pickerStyle(.segmented)
            .fixedSize()
        } run: {
            let format = self.format
            let dpi = self.dpi
            model.runEach { url, folder, _ in
                let outputs = try PDFTools.exportPages(url, format: format, dpi: dpi, outputFolder: folder)
                return JobOutput(files: outputs, detail: "\(outputs.count) image\(outputs.count == 1 ? "" : "s") saved")
            }
        }
    }
}
