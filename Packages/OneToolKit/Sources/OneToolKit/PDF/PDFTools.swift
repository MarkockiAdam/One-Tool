import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum PDFPageSize: String, CaseIterable, Identifiable, Sendable {
    case fitImage, a4, letter
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .fitImage: return "Fit to image"
        case .a4: return "A4"
        case .letter: return "US Letter"
        }
    }
    /// Portrait size in points (1/72 inch).
    var portraitSize: CGSize? {
        switch self {
        case .fitImage: return nil
        case .a4: return CGSize(width: 595, height: 842)
        case .letter: return CGSize(width: 612, height: 792)
        }
    }
}

public enum PDFSplitMode: Equatable, Sendable {
    /// One file per page.
    case everyPage
    /// Chunks of N pages.
    case everyNPages(Int)
    /// One file per typed range, e.g. "1-3, 5".
    case ranges(String)
}

public enum PDFCompressionLevel: String, CaseIterable, Identifiable, Sendable {
    case light, strong, extreme
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .light: return "Light — keeps text selectable"
        case .strong: return "Strong — 150 DPI, text becomes an image"
        case .extreme: return "Extreme — 96 DPI, smallest file"
        }
    }
    var rasterDPI: Double? {
        switch self {
        case .light: return nil
        case .strong: return 150
        case .extreme: return 96
        }
    }
    var jpegQuality: Double {
        switch self {
        case .light: return 0.75
        case .strong: return 0.6
        case .extreme: return 0.45
        }
    }
}

public struct PDFCompressionResult: Sendable {
    public let input: URL
    /// `nil` when compression couldn’t beat the original (the original is kept).
    public let output: URL?
    public let inputBytes: Int64
    public let outputBytes: Int64
}

public enum PDFTools {
    // MARK: Reading

    public static func open(_ url: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else { throw ToolError.unreadable(url.lastPathComponent) }
        if document.isLocked {
            throw ToolError.invalidInput("“\(url.lastPathComponent)” is password-protected. Open it with the Unlock PDF tool first.")
        }
        return document
    }

    public static func pageCount(of url: URL) -> Int? {
        PDFDocument(url: url)?.pageCount
    }

    // MARK: Merge / combine (PDFs and images, in order)

    public static func combine(_ inputs: [URL], pageSize: PDFPageSize = .fitImage, to output: URL) throws {
        guard !inputs.isEmpty else { throw ToolError.invalidInput("Add at least one file.") }
        let result = PDFDocument()
        var keepAlive: [PDFDocument] = [] // source documents must outlive their copied pages until we save
        for url in inputs {
            let document: PDFDocument
            if isImage(url) {
                let data = try imagePageData(for: url, pageSize: pageSize)
                guard let imageDocument = PDFDocument(data: data) else { throw ToolError.unreadable(url.lastPathComponent) }
                document = imageDocument
            } else {
                document = try open(url)
            }
            keepAlive.append(document)
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index)?.copy() as? PDFPage else { continue }
                result.insert(page, at: result.pageCount)
            }
        }
        guard result.pageCount > 0 else { throw ToolError.invalidInput("Those files don’t contain any pages.") }
        guard result.write(to: output) else { throw ToolError.writeFailed(output.lastPathComponent) }
        _ = keepAlive
    }

    // MARK: Split / extract

    public static func split(_ input: URL, mode: PDFSplitMode, outputFolder: URL? = nil) throws -> [URL] {
        let document = try open(input)
        let count = document.pageCount
        guard count > 0 else { throw ToolError.invalidInput("This PDF has no pages.") }

        let ranges: [ClosedRange<Int>]
        switch mode {
        case .everyPage:
            ranges = (1...count).map { $0...$0 }
        case .everyNPages(let n):
            guard n > 0 else { throw ToolError.invalidInput("Choose at least 1 page per file.") }
            ranges = stride(from: 1, through: count, by: n).map { $0...min($0 + n - 1, count) }
        case .ranges(let text):
            ranges = try PageRanges.parse(text, pageCount: count)
        }

        let baseName = input.deletingPathExtension().lastPathComponent
        let parent = outputFolder ?? input.deletingLastPathComponent()
        let folder = ranges.count > 1 ? try OutputNaming.makeUniqueFolder(in: parent, named: "\(baseName) (split)") : parent

        var outputs: [URL] = []
        for range in ranges {
            let part = PDFDocument()
            for pageNumber in range {
                if let page = document.page(at: pageNumber - 1)?.copy() as? PDFPage {
                    part.insert(page, at: part.pageCount)
                }
            }
            let url = OutputNaming.uniqueURL(in: folder, baseName: "\(baseName) p\(PageRanges.label(range))", pathExtension: "pdf")
            guard part.write(to: url) else { throw ToolError.writeFailed(url.lastPathComponent) }
            outputs.append(url)
        }
        return outputs
    }

    /// Copies the chosen pages, in the order typed, into one new PDF.
    public static func extractPages(_ input: URL, pages text: String, outputFolder: URL? = nil) throws -> URL {
        let document = try open(input)
        let ranges = try PageRanges.parse(text, pageCount: document.pageCount)
        let result = PDFDocument()
        for range in ranges {
            for pageNumber in range {
                if let page = document.page(at: pageNumber - 1)?.copy() as? PDFPage {
                    result.insert(page, at: result.pageCount)
                }
            }
        }
        let output = OutputNaming.outputURL(for: input, suffix: "pages", pathExtension: "pdf", in: outputFolder)
        let written = withExtendedLifetime(document) { result.write(to: output) }
        guard written else { throw ToolError.writeFailed(output.lastPathComponent) }
        return output
    }

    // MARK: Compress

    public static func compress(_ input: URL, level: PDFCompressionLevel, outputFolder: URL? = nil) throws -> PDFCompressionResult {
        let document = try open(input)
        let output = OutputNaming.outputURL(for: input, suffix: "compressed", pathExtension: "pdf", in: outputFolder)

        if let dpi = level.rasterDPI {
            try rasterize(document, dpi: dpi, quality: level.jpegQuality, to: output)
        } else {
            let options: [PDFDocumentWriteOption: Any] = [
                .saveImagesAsJPEGOption: true,
                .optimizeImagesForScreenOption: true,
            ]
            guard document.write(to: output, withOptions: options) else {
                throw ToolError.writeFailed(output.lastPathComponent)
            }
        }

        let inputBytes = FileInfo.size(of: input)
        let outputBytes = FileInfo.size(of: output)
        if outputBytes >= inputBytes {
            try? FileManager.default.removeItem(at: output)
            return PDFCompressionResult(input: input, output: nil, inputBytes: inputBytes, outputBytes: inputBytes)
        }
        return PDFCompressionResult(input: input, output: output, inputBytes: inputBytes, outputBytes: outputBytes)
    }

    // MARK: PDF → images

    public static func exportPages(_ input: URL, format: ImageFormat, dpi: Double, outputFolder: URL? = nil) throws -> [URL] {
        let document = try open(input)
        guard document.pageCount > 0 else { throw ToolError.invalidInput("This PDF has no pages.") }
        let baseName = input.deletingPathExtension().lastPathComponent
        let parent = outputFolder ?? input.deletingLastPathComponent()
        let folder = document.pageCount > 1 ? try OutputNaming.makeUniqueFolder(in: parent, named: "\(baseName) (images)") : parent
        let digits = String(document.pageCount).count

        var outputs: [URL] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index), let image = render(page, dpi: dpi) else {
                throw ToolError.unreadable("\(input.lastPathComponent), page \(index + 1)")
            }
            let number = String(format: "%0\(digits)d", index + 1)
            let url = OutputNaming.uniqueURL(in: folder, baseName: "\(baseName) \(number)", pathExtension: format.fileExtension)
            try ImageProcessor.write(image, to: url, format: format, quality: 0.85, metadata: [:])
            outputs.append(url)
        }
        return outputs
    }

    // MARK: Rendering helpers

    /// Renders a page upright (page rotation applied, annotations included) on white.
    public static func render(_ page: PDFPage, dpi: Double) -> CGImage? {
        let bounds = page.bounds(for: .cropBox)
        let quarterTurns = ((page.rotation / 90) % 4 + 4) % 4
        let pointSize = quarterTurns % 2 == 1 ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        let scale = dpi / 72
        let width = Int((pointSize.width * scale).rounded())
        let height = Int((pointSize.height * scale).rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        let thumbnail = page.thumbnail(of: NSSize(width: width, height: height), for: .cropBox)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        thumbnail.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    static func rasterize(_ document: PDFDocument, dpi: Double, quality: Double, to output: URL) throws {
        guard let context = CGContext(output as CFURL, mediaBox: nil, nil) else {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index), let image = render(page, dpi: dpi) else { continue }
            let pageRect = CGRect(x: 0, y: 0, width: Double(image.width) * 72 / dpi, height: Double(image.height) * 72 / dpi)
            let jpeg = try ImageProcessor.jpegData(image, quality: quality)
            guard let provider = CGDataProvider(data: jpeg as CFData),
                  let jpegImage = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
                continue
            }
            var box = pageRect
            let boxData = Data(bytes: &box, count: MemoryLayout<CGRect>.size) as CFData
            context.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
            context.draw(jpegImage, in: pageRect)
            context.endPDFPage()
        }
        context.closePDF()
    }

    static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image) && !type.conforms(to: .pdf)
    }

    /// A one-page PDF containing the image, JPEG-compressed, sized for the chosen paper.
    static func imagePageData(for url: URL, pageSize: PDFPageSize) throws -> Data {
        let name = url.lastPathComponent
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let size = ImageProcessor.uprightPixelSize(of: url) else { throw ToolError.unreadable(name) }
        let longest = Int(max(size.width, size.height))
        var image = try ImageProcessor.loadUpright(source, maxPixelSize: min(longest, 3508), name: name)
        if ImageProcessor.hasAlpha(image) {
            image = try ImageProcessor.redraw(image, width: image.width, height: image.height, flattenOnWhite: true, name: name)
        }
        let jpeg = try ImageProcessor.jpegData(image, quality: 0.85)
        guard let provider = CGDataProvider(data: jpeg as CFData),
              let jpegImage = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
            throw ToolError.unreadable(name)
        }

        let imageSize = CGSize(width: image.width, height: image.height)
        let landscape = imageSize.width > imageSize.height
        var mediaBox: CGRect
        var drawRect: CGRect
        if let portrait = pageSize.portraitSize {
            let page = landscape ? CGSize(width: portrait.height, height: portrait.width) : portrait
            mediaBox = CGRect(origin: .zero, size: page)
            drawRect = aspectFit(imageSize, in: mediaBox.insetBy(dx: 24, dy: 24))
        } else {
            // Longest side of an A4 page, keeping the image's shape.
            let scale = 842 / max(imageSize.width, imageSize.height)
            mediaBox = CGRect(x: 0, y: 0, width: (imageSize.width * scale).rounded(), height: (imageSize.height * scale).rounded())
            drawRect = mediaBox
        }

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw ToolError.writeFailed(name)
        }
        context.beginPDFPage(nil)
        context.draw(jpegImage, in: drawRect)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    static func aspectFit(_ size: CGSize, in rect: CGRect) -> CGRect {
        let scale = min(rect.width / size.width, rect.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: rect.midX - fitted.width / 2, y: rect.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
    }
}
