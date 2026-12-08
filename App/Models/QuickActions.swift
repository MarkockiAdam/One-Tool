import AppKit
import Foundation
import OneToolKit
import UniformTypeIdentifiers

/// What kind of file something is, for choosing quick actions on Home.
enum FileKind: Hashable {
    case image, pdf, video, audio, archive, other

    static func of(_ url: URL) -> FileKind {
        if FileInfo.isDirectory(url) { return .other }
        if ArchiveTools.canExtract(url) { return .archive }
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType) ?? UTType(filenameExtension: url.pathExtension)
        guard let type else { return .other }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || MediaTools.videoExtensions.contains(url.pathExtension.lowercased()) { return .video }
        if type.conforms(to: .audio) { return .audio }
        return .other
    }
}

/// A one-click outcome on Home: "drop the file on the result you want".
enum QuickAction: String, CaseIterable, Identifiable {
    case makeSmaller, underOneMB, underTenMB, underTwentyFiveMB
    case toJPG, toPNG, toPDF, combinePDF, copyText
    case pdfText, pdfImages, pageNumbers
    case toGIF, getAudio
    case unzip, zip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .makeSmaller: return "Make smaller"
        case .underOneMB: return "Under 1 MB"
        case .underTenMB: return "Under 10 MB"
        case .underTwentyFiveMB: return "Under 25 MB"
        case .toJPG: return "Convert to JPG"
        case .toPNG: return "Convert to PNG"
        case .toPDF: return "Make a PDF"
        case .combinePDF: return "Combine into one PDF"
        case .copyText: return "Copy the text"
        case .pdfText: return "Get the text"
        case .pdfImages: return "Save pages as images"
        case .pageNumbers: return "Add page numbers"
        case .toGIF: return "Make a GIF"
        case .getAudio: return "Get the audio"
        case .unzip: return "Extract"
        case .zip: return "Zip"
        }
    }

    var subtitle: String {
        switch self {
        case .makeSmaller: return "Good quality, smaller file"
        case .underOneMB: return "Fits most upload forms"
        case .underTenMB: return "Fits Moodle and Canvas"
        case .underTwentyFiveMB: return "Fits a Gmail attachment"
        case .toJPG: return "Opens everywhere"
        case .toPNG: return "Sharp, no quality loss"
        case .toPDF: return "One page per image"
        case .combinePDF: return "In the order you dropped them"
        case .copyText: return "Ready to paste with ⌘V"
        case .pdfText: return "Saved as a .txt file"
        case .pdfImages: return "One PNG per page"
        case .pageNumbers: return "“1 / 12” on every page"
        case .toGIF: return "First 20 seconds, looping"
        case .getAudio: return "Saved as .m4a"
        case .unzip: return "Into a folder next to it"
        case .zip: return "One file, easy to send"
        }
    }

    var symbol: String {
        switch self {
        case .makeSmaller: return "arrow.down.right.and.arrow.up.left"
        case .underOneMB, .underTenMB, .underTwentyFiveMB: return "scalemass"
        case .toJPG, .toPNG: return "arrow.triangle.2.circlepath"
        case .toPDF, .combinePDF: return "doc.richtext"
        case .copyText, .pdfText: return "text.viewfinder"
        case .pdfImages: return "photo.stack"
        case .pageNumbers: return "number.square"
        case .toGIF: return "film.stack"
        case .getAudio: return "waveform"
        case .unzip: return "shippingbox"
        case .zip: return "archivebox"
        }
    }

    /// The full tool to open for more control over the same job.
    /// The full tool for these files ("Make smaller" means a different tool for a PDF or a video).
    func fineTuneTool(for files: [URL]) -> ToolID {
        guard self == .makeSmaller, let first = files.first else { return tool }
        switch FileKind.of(first) {
        case .pdf: return .pdfCompress
        case .video: return .videoCompress
        default: return tool
        }
    }

    var tool: ToolID {
        switch self {
        case .makeSmaller: return .imageCompress
        case .underOneMB, .underTenMB, .underTwentyFiveMB: return .fitToSize
        case .toJPG, .toPNG: return .imageConvert
        case .toPDF: return .imagesToPDF
        case .combinePDF: return .pdfMerge
        case .copyText: return .copyText
        case .pdfText: return .pdfToText
        case .pdfImages: return .pdfToImages
        case .pageNumbers: return .pdfStamp
        case .toGIF: return .videoToGIF
        case .getAudio: return .extractAudio
        case .unzip: return .unzip
        case .zip: return .zip
        }
    }

    /// One result for all the files together (rather than one per file).
    var combinesFiles: Bool { self == .toPDF || self == .combinePDF || self == .zip }

    /// Recognised text is put on the clipboard when the run ends.
    var copiesToClipboard: Bool { self == .copyText }

    var countsSavings: Bool {
        switch self {
        case .makeSmaller, .underOneMB, .underTenMB, .underTwentyFiveMB: return true
        default: return false
        }
    }

    // MARK: Choosing

    /// The most useful outcomes for these files, best first (at most 6).
    static func suggestions(for urls: [URL]) -> [QuickAction] {
        guard !urls.isEmpty else { return [] }
        let kinds = Set(urls.map(FileKind.of))
        if kinds == [.image] {
            let allJPEG = urls.allSatisfy { ["jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            return [.makeSmaller, .underOneMB, allJPEG ? .toPNG : .toJPG, .toPDF, .copyText, .zip]
        }
        if kinds == [.pdf] {
            return [.makeSmaller, .underTenMB, urls.count > 1 ? .combinePDF : .pageNumbers, .pdfText, .pdfImages, .zip]
        }
        if kinds == [.video] {
            return [.makeSmaller, .underTwentyFiveMB, .toGIF, .getAudio, .zip]
        }
        if kinds == [.archive] {
            return [.unzip]
        }
        if kinds.isSubset(of: [.image, .pdf]) {
            return [.combinePDF, .zip]
        }
        return [.zip]
    }

    // MARK: Running (the same tested engine the tools use, with good defaults)

    var eachWork: EachWork {
        let action = self
        return { url, folder, progress in
            try await action.runOne(url, folder: folder, progress: progress)
        }
    }

    var allWork: AllWork {
        let action = self
        return { inputs, folder, _ in
            try await action.runAll(inputs, folder: folder)
        }
    }

    private func runOne(_ url: URL, folder: URL?, progress: @escaping ProgressReport) async throws -> JobOutput {
        switch self {
        case .makeSmaller:
            switch FileKind.of(url) {
            case .pdf:
                let result = try PDFTools.compress(url, level: .light, outputFolder: folder)
                guard let output = result.output else { return JobOutput(files: [], detail: "Already well compressed. Original kept.") }
                return JobOutput(files: [output], detail: FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))
            case .video:
                let before = FileInfo.size(of: url)
                let output = try await MediaTools.compressVideo(url, preset: .h264_720, outputFolder: folder, progress: progress)
                return JobOutput(files: [output], detail: FileInfo.comparison(from: before, to: FileInfo.size(of: output)))
            default:
                let options = ImageOptions(quality: 0.7, onlyKeepIfSmaller: true, outputSuffix: "compressed")
                let result = try ImageProcessor.process(url, options: options, outputFolder: folder)
                guard let output = result.output else { return JobOutput(files: [], detail: "Already as small as it gets. Original kept.") }
                return JobOutput(files: [output], detail: FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))
            }
        case .underOneMB, .underTenMB, .underTwentyFiveMB:
            let limit: Int64 = self == .underOneMB ? 1_000_000 : (self == .underTenMB ? 10_000_000 : 25_000_000)
            let result = try await SizeFitter.fit(url, maxBytes: limit, outputFolder: folder, progress: progress)
            var detail = FileInfo.comparison(from: result.inputBytes, to: result.outputBytes)
            if !result.metTarget { detail += ". This is as small as it can go." }
            return JobOutput(files: [result.output], detail: detail)
        case .toJPG, .toPNG:
            let options = ImageOptions(format: self == .toJPG ? .jpeg : .png, quality: 0.85)
            let result = try ImageProcessor.process(url, options: options, outputFolder: folder)
            let files = result.output.map { [$0] } ?? []
            return JobOutput(files: files, detail: "\(result.pixelWidth)×\(result.pixelHeight) · \(FileInfo.formatted(result.outputBytes))")
        case .copyText:
            let text = TextRecognizer.plainText(try TextRecognizer.recognize(url: url))
            guard !text.isEmpty else { throw ToolError.invalidInput("No text found in this image.") }
            return JobOutput(files: [], detail: text)
        case .pdfText:
            let result = try PDFTools.extractText(url, outputFolder: folder, progress: progress)
            return JobOutput(files: [result.output], detail: "\(result.pageCount) page\(result.pageCount == 1 ? "" : "s") of text")
        case .pdfImages:
            let outputs = try PDFTools.exportPages(url, format: .png, dpi: 150, outputFolder: folder)
            return JobOutput(files: outputs, detail: "\(outputs.count) image\(outputs.count == 1 ? "" : "s")")
        case .pageNumbers:
            let output = try PDFTools.stamp(url, options: PDFStampOptions(pageNumbers: .ofTotal), outputFolder: folder)
            return JobOutput(files: [output], detail: "Numbered \(PDFTools.pageCount(of: output) ?? 0) pages")
        case .toGIF:
            let output = try await MediaTools.makeGIF(url, outputFolder: folder, progress: progress)
            return JobOutput(files: [output], detail: FileInfo.formatted(FileInfo.size(of: output)))
        case .getAudio:
            let output = try await MediaTools.extractAudio(url, outputFolder: folder, progress: progress)
            return JobOutput(files: [output], detail: FileInfo.formatted(FileInfo.size(of: output)))
        case .unzip:
            let output = try await ArchiveTools.extract(url, outputFolder: folder)
            return JobOutput(files: [output], detail: "Extracted")
        case .toPDF, .combinePDF, .zip:
            return try await runAll([url], folder: folder)
        }
    }

    private func runAll(_ inputs: [URL], folder: URL?) async throws -> JobOutput {
        guard let first = inputs.first else { throw ToolError.invalidInput("Add at least one file.") }
        let directory = folder ?? first.deletingLastPathComponent()
        switch self {
        case .zip:
            let output = ArchiveTools.defaultZipURL(for: inputs, in: folder)
            try await ArchiveTools.zip(inputs, to: output)
            return JobOutput(files: [output], detail: FileInfo.formatted(FileInfo.size(of: output)))
        default:
            let allImages = inputs.allSatisfy { FileKind.of($0) == .image }
            let base = inputs.count == 1 ? first.deletingPathExtension().lastPathComponent : (allImages ? "Images" : "Combined")
            let output = OutputNaming.uniqueURL(in: directory, baseName: base, pathExtension: "pdf")
            try PDFTools.combine(inputs, pageSize: allImages ? .a4 : .fitImage, to: output)
            let pages = PDFTools.pageCount(of: output) ?? 0
            return JobOutput(files: [output], detail: "\(pages) page\(pages == 1 ? "" : "s") · \(FileInfo.formatted(FileInfo.size(of: output)))")
        }
    }
}
