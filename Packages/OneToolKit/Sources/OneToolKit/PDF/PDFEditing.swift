import CoreGraphics
import CoreText
import Foundation
import PDFKit

public enum PageNumberStyle: String, CaseIterable, Identifiable, Sendable {
    case plain, ofTotal, pageOfTotal
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .plain: return "1"
        case .ofTotal: return "1 / 12"
        case .pageOfTotal: return "Page 1 of 12"
        }
    }

    public func label(page: Int, total: Int) -> String {
        switch self {
        case .plain: return "\(page)"
        case .ofTotal: return "\(page) / \(total)"
        case .pageOfTotal: return "Page \(page) of \(total)"
        }
    }
}

public struct PDFStampOptions: Equatable, Sendable {
    /// Big diagonal text across every page, e.g. "DRAFT". Empty means no watermark.
    public var watermark: String
    /// 0…1. Low values keep the page readable.
    public var watermarkOpacity: Double
    /// `nil` means no page numbers.
    public var pageNumbers: PageNumberStyle?

    public init(watermark: String = "", watermarkOpacity: Double = 0.18, pageNumbers: PageNumberStyle? = nil) {
        self.watermark = watermark
        self.watermarkOpacity = watermarkOpacity
        self.pageNumbers = pageNumbers
    }

    var trimmedWatermark: String { watermark.trimmingCharacters(in: .whitespacesAndNewlines) }
}

public struct PDFTextResult: Sendable {
    public let output: URL
    public let pageCount: Int
    /// Pages whose text came from reading the page image (scans).
    public let scannedPages: Int
    public let characters: Int
}

extension PDFTools {
    // MARK: Passwords

    /// Saves a copy that needs `password` to open.
    public static func protect(_ input: URL, password: String, outputFolder: URL? = nil) throws -> URL {
        guard !password.isEmpty else { throw ToolError.invalidInput("Type a password first.") }
        let document = try open(input)
        let output = OutputNaming.outputURL(for: input, suffix: "locked", pathExtension: "pdf", in: outputFolder)
        let options: [PDFDocumentWriteOption: Any] = [.userPasswordOption: password, .ownerPasswordOption: password]
        guard document.write(to: output, withOptions: options) else { throw ToolError.writeFailed(output.lastPathComponent) }
        return output
    }

    /// Saves a copy with the password and any copy/print restrictions removed.
    public static func unlock(_ input: URL, password: String, outputFolder: URL? = nil) throws -> URL {
        let name = input.lastPathComponent
        guard let document = PDFDocument(url: input) else { throw ToolError.unreadable(name) }
        if document.isLocked {
            guard document.unlock(withPassword: password) else {
                throw ToolError.invalidInput("That password doesn’t open “\(name)”. Check it and try again.")
            }
        } else if !document.isEncrypted {
            throw ToolError.invalidInput("“\(name)” isn’t password-protected, so there’s nothing to unlock.")
        }
        // Copying the pages into a fresh document leaves the encryption behind.
        let result = PDFDocument()
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index)?.copy() as? PDFPage else { continue }
            result.insert(page, at: result.pageCount)
        }
        guard result.pageCount > 0 else { throw ToolError.unreadable(name) }
        let output = OutputNaming.outputURL(for: input, suffix: "unlocked", pathExtension: "pdf", in: outputFolder)
        // The copied pages still read from the original document, so keep it alive until the file is written.
        let written = withExtendedLifetime(document) { result.write(to: output) }
        guard written else { throw ToolError.writeFailed(output.lastPathComponent) }
        return output
    }

    // MARK: Rotate

    /// Turns the chosen pages (all when `pages` is empty) clockwise by `degrees` (90, 180 or 270).
    public static func rotate(_ input: URL, degrees: Int, pages text: String = "", outputFolder: URL? = nil) throws -> URL {
        guard degrees % 90 == 0 else { throw ToolError.invalidInput("Pages can only turn in steps of 90°.") }
        let document = try open(input)
        let count = document.pageCount
        guard count > 0 else { throw ToolError.invalidInput("This PDF has no pages.") }
        var selected = Set(1...count)
        if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            selected = Set(try PageRanges.parse(text, pageCount: count).flatMap { Array($0) })
        }
        for index in 0..<count where selected.contains(index + 1) {
            guard let page = document.page(at: index) else { continue }
            page.rotation = ((page.rotation + degrees) % 360 + 360) % 360
        }
        let output = OutputNaming.outputURL(for: input, suffix: "rotated", pathExtension: "pdf", in: outputFolder)
        guard document.write(to: output) else { throw ToolError.writeFailed(output.lastPathComponent) }
        return output
    }

    // MARK: Watermark and page numbers

    /// Redraws every page (text stays sharp and selectable) with a watermark and/or page numbers on top.
    public static func stamp(_ input: URL, options: PDFStampOptions, outputFolder: URL? = nil) throws -> URL {
        let watermark = options.trimmedWatermark
        guard !watermark.isEmpty || options.pageNumbers != nil else {
            throw ToolError.invalidInput("Choose a watermark, page numbers, or both.")
        }
        let document = try open(input)
        let total = document.pageCount
        guard total > 0 else { throw ToolError.invalidInput("This PDF has no pages.") }
        let output = OutputNaming.outputURL(for: input, suffix: "stamped", pathExtension: "pdf", in: outputFolder)
        guard let context = CGContext(output as CFURL, mediaBox: nil, nil) else {
            throw ToolError.writeFailed(output.lastPathComponent)
        }

        for index in 0..<total {
            guard let page = document.page(at: index), let pageRef = page.pageRef else { continue }
            let box = pageRef.getBoxRect(.cropBox)
            let quarterTurns = ((Int(pageRef.rotationAngle) / 90) % 4 + 4) % 4
            let size = quarterTurns % 2 == 1 ? CGSize(width: box.height, height: box.width) : box.size
            var mediaBox = CGRect(origin: .zero, size: size)
            let boxData = Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size) as CFData
            context.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)

            // The original page, upright (its rotation is baked in).
            context.saveGState()
            context.concatenate(pageRef.getDrawingTransform(.cropBox, rect: mediaBox, rotate: 0, preserveAspectRatio: true))
            context.clip(to: box)
            context.drawPDFPage(pageRef)
            context.restoreGState()

            if !watermark.isEmpty {
                let diagonal = (size.width * size.width + size.height * size.height).squareRoot()
                let widthAt100 = textWidth(watermark, fontSize: 100)
                let fontSize = min(160, max(12, diagonal * 0.6 / max(widthAt100, 1) * 100))
                drawCentredText(watermark, fontSize: fontSize, bold: true,
                                color: CGColor(gray: 0.35, alpha: min(max(options.watermarkOpacity, 0.05), 1)),
                                at: CGPoint(x: size.width / 2, y: size.height / 2),
                                angle: atan2(size.height, size.width), in: context)
            }
            if let style = options.pageNumbers {
                drawCentredText(style.label(page: index + 1, total: total), fontSize: 10, bold: false,
                                color: CGColor(gray: 0.25, alpha: 1),
                                at: CGPoint(x: size.width / 2, y: 22), angle: 0, in: context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return output
    }

    static func textLine(_ string: String, fontSize: CGFloat, bold: Bool, color: CGColor) -> CTLine {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
    }

    static func textWidth(_ string: String, fontSize: CGFloat) -> CGFloat {
        let line = textLine(string, fontSize: fontSize, bold: true, color: CGColor(gray: 0, alpha: 1))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    static func drawCentredText(_ string: String, fontSize: CGFloat, bold: Bool, color: CGColor,
                                at point: CGPoint, angle: CGFloat, in context: CGContext) {
        let line = textLine(string, fontSize: fontSize, bold: bold, color: color)
        let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        context.saveGState()
        context.translateBy(x: point.x, y: point.y)
        context.rotate(by: angle)
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: -width / 2, y: -fontSize * 0.35)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    // MARK: PDF → text

    /// Saves all the text in a PDF as a .txt file. Scanned pages are read with on-device OCR.
    public static func extractText(_ input: URL, readScans: Bool = true, outputFolder: URL? = nil,
                                   progress: ((Double) -> Void)? = nil) throws -> PDFTextResult {
        let document = try open(input)
        let count = document.pageCount
        guard count > 0 else { throw ToolError.invalidInput("This PDF has no pages.") }
        var pages: [String] = []
        var scanned = 0
        for index in 0..<count {
            guard let page = document.page(at: index) else { continue }
            var text = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            // Almost no real text usually means the page is a picture of text (a scan or photo).
            // A page with a little real text (e.g. just a page number) gets the quicker recognizer.
            if readScans, text.count < 20, let image = render(page, dpi: text.isEmpty ? 200 : 150) {
                let lines = (try? TextRecognizer.recognize(image: image, fast: !text.isEmpty)) ?? []
                let recognized = TextRecognizer.plainText(lines)
                if recognized.count > text.count {
                    text = recognized
                    scanned += 1
                }
            }
            pages.append(text)
            progress?(Double(index + 1) / Double(count))
        }
        let body = pages.enumerated()
            .map { count > 1 ? "— Page \($0.offset + 1) —\n\n\($0.element)" : $0.element }
            .joined(separator: "\n\n")
        guard pages.contains(where: { !$0.isEmpty }) else {
            throw ToolError.invalidInput("No text found in “\(input.lastPathComponent)”.")
        }
        let output = OutputNaming.outputURL(for: input, suffix: nil, pathExtension: "txt", in: outputFolder)
        do {
            try body.write(to: output, atomically: true, encoding: .utf8)
        } catch {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        return PDFTextResult(output: output, pageCount: count, scannedPages: scanned,
                             characters: pages.reduce(0) { $0 + $1.count })
    }
}
