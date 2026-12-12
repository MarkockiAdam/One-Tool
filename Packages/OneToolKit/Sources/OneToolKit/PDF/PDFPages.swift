import CoreGraphics
import CoreText
import Foundation
import PDFKit

// Places on a page are normalized rectangles (0…1) with the origin at the top-left of the page as you see it
// (its rotation applied). That is the same system `Annotation` uses for images.

// MARK: - Organize

/// One page of the new PDF: which page it comes from, and how far to turn it.
public struct PDFPagePlan: Equatable, Sendable {
    /// Zero-based page in the original.
    public var page: Int
    /// Extra clockwise turn: 0, 90, 180 or 270.
    public var turn: Int

    public init(page: Int, turn: Int = 0) {
        self.page = page
        self.turn = turn
    }
}

extension PDFTools {
    /// Saves a new PDF with exactly these pages, in this order.
    public static func organize(_ input: URL, pages: [PDFPagePlan], outputFolder: URL? = nil) throws -> URL {
        let document = try open(input)
        guard !pages.isEmpty else { throw ToolError.invalidInput("Keep at least one page.") }
        let result = PDFDocument()
        for plan in pages {
            guard let page = document.page(at: plan.page)?.copy() as? PDFPage else {
                throw ToolError.invalidInput("“\(input.lastPathComponent)” has no page \(plan.page + 1).")
            }
            page.rotation = ((page.rotation + plan.turn) % 360 + 360) % 360
            result.insert(page, at: result.pageCount)
        }
        let output = OutputNaming.outputURL(for: input, suffix: "organized", pathExtension: "pdf", in: outputFolder)
        let written = withExtendedLifetime(document) { result.write(to: output) }
        guard written else { throw ToolError.writeFailed(output.lastPathComponent) }
        return output
    }

    // MARK: Page geometry

    /// The size of a page as you see it, in points.
    static func uprightSize(of page: PDFPage) -> CGSize {
        let box = page.bounds(for: .cropBox)
        return (page.rotation / 90) % 2 == 0 ? box.size : CGSize(width: box.height, height: box.width)
    }

    /// A rectangle in the page's own coordinates → a normalized place on the page as you see it.
    static func normalizedPlace(of rect: CGRect, on page: PDFPage) -> CGRect {
        let box = page.bounds(for: .cropBox)
        guard box.width > 0, box.height > 0 else { return .zero }
        func place(_ p: CGPoint) -> CGPoint {
            let x = (p.x - box.minX) / box.width, y = (p.y - box.minY) / box.height // bottom-left origin
            switch ((page.rotation / 90) % 4 + 4) % 4 {
            case 1: return CGPoint(x: y, y: x)
            case 2: return CGPoint(x: 1 - x, y: y)
            case 3: return CGPoint(x: 1 - y, y: 1 - x)
            default: return CGPoint(x: x, y: 1 - y)
            }
        }
        let a = place(CGPoint(x: rect.minX, y: rect.minY)), b = place(CGPoint(x: rect.maxX, y: rect.maxY))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    /// A picture of one page the right way up, about `maxPixels` on its longest side.
    public static func pageImage(_ input: URL, page index: Int, maxPixels: Double) throws -> CGImage {
        let document = try open(input)
        guard let page = document.page(at: index) else { throw ToolError.unreadable(input.lastPathComponent) }
        let size = uprightSize(of: page)
        guard let image = render(page, dpi: maxPixels / max(size.width, size.height, 1) * 72) else {
            throw ToolError.unreadable(input.lastPathComponent)
        }
        return image
    }
}

// MARK: - Sign

/// A signature drawn by hand or typed. It is drawn as lines, not pixels, so it stays sharp when you zoom in.
public struct PDFSignature: @unchecked Sendable {
    public enum Ink: String, CaseIterable, Identifiable, Sendable {
        case black, blue
        public var id: String { rawValue }
        public var title: String { rawValue.capitalized }
        public var color: CGColor {
            switch self {
            case .black: return CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 1)
            case .blue: return CGColor(srgbRed: 0.10, green: 0.22, blue: 0.62, alpha: 1)
            }
        }
    }

    private enum Shape {
        /// The pen's path, and how thick the pen is.
        case pen(CGPath, width: CGFloat)
        case text(CTLine)
    }

    private let shape: Shape
    /// What the ink covers, in the shape's own coordinates (y up).
    private let bounds: CGRect
    private let ink: Ink

    /// Width divided by height.
    public var aspect: CGFloat { bounds.width / bounds.height }

    /// Lines drawn with the mouse or trackpad (origin top-left). `nil` when nothing was drawn.
    public init?(strokes: [[CGPoint]], penWidth: CGFloat = 3, ink: Ink = .black) {
        let path = Self.smoothPath(strokes)
        guard !path.isEmpty else { return nil }
        let box = path.boundingBoxOfPath.insetBy(dx: -penWidth, dy: -penWidth)
        guard box.width > penWidth * 2.5 || box.height > penWidth * 2.5 else { return nil }
        shape = .pen(path, width: penWidth)
        bounds = box
        self.ink = ink
    }

    /// A name in a handwriting font. `nil` when the name is empty.
    public init?(name: String, ink: Ink = .black) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let font = CTFontCreateWithName("SnellRoundhand-Bold" as CFString, 100, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: name, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink.color,
        ]))
        let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard box.width > 1, box.height > 1 else { return nil }
        shape = .text(line)
        bounds = box.insetBy(dx: -4, dy: -4)
        self.ink = ink
    }

    /// Draws the signature to fill `rect` (y up).
    func draw(in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / bounds.width, y: rect.height / bounds.height)
        switch shape {
        case .pen(let path, let width):
            // Drawn points have y going down, so turn them over.
            context.translateBy(x: -bounds.minX, y: bounds.maxY)
            context.scaleBy(x: 1, y: -1)
            context.addPath(path)
            context.setStrokeColor(ink.color)
            context.setLineWidth(width)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
        case .text(let line):
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -bounds.minX, y: -bounds.minY)
            CTLineDraw(line, context)
        }
        context.restoreGState()
    }

    /// A see-through picture of the signature, for the preview.
    public func image(width: Int) -> CGImage? {
        let height = max(1, Int((CGFloat(width) / aspect).rounded()))
        guard width > 0, let context = ImageFile.context(width: width, height: height) else { return nil }
        draw(in: CGRect(x: 0, y: 0, width: width, height: height), context: context)
        return context.makeImage()
    }

    /// Joins the points with soft curves, so a mouse-drawn line doesn't look like a saw.
    private static func smoothPath(_ strokes: [[CGPoint]]) -> CGPath {
        let path = CGMutablePath()
        for points in strokes {
            guard let first = points.first else { continue }
            path.move(to: first)
            if points.count < 3 {
                path.addLine(to: points.last == first ? CGPoint(x: first.x + 0.1, y: first.y) : points[points.count - 1])
                continue
            }
            for index in 1..<(points.count - 1) {
                let here = points[index], next = points[index + 1]
                path.addQuadCurve(to: CGPoint(x: (here.x + next.x) / 2, y: (here.y + next.y) / 2), control: here)
            }
            path.addLine(to: points[points.count - 1])
        }
        return path
    }
}

/// Where a signature goes.
public struct PDFSignaturePlace: Equatable, Sendable {
    /// Zero-based.
    public var page: Int
    /// Normalized, origin top-left.
    public var box: CGRect

    public init(page: Int, box: CGRect) {
        self.page = page
        self.box = box
    }
}

extension PDFTools {
    /// Saves a copy with the signature drawn into the chosen pages. The other pages are kept exactly as they are.
    /// On a signed page, filled-in form answers become part of the page, so they can't be changed later.
    public static func sign(_ input: URL, signature: PDFSignature, places: [PDFSignaturePlace], outputFolder: URL? = nil) throws -> URL {
        guard !places.isEmpty else { throw ToolError.invalidInput("Click on the page where your signature should go.") }
        let document = try open(input)
        var signedPages: [PDFDocument] = [] // must outlive their pages until the file is written
        for (index, marks) in Dictionary(grouping: places, by: \.page) {
            guard let page = document.page(at: index) else {
                throw ToolError.invalidInput("“\(input.lastPathComponent)” has no page \(index + 1).")
            }
            let size = uprightSize(of: page)
            let data = NSMutableData()
            var box = CGRect(origin: .zero, size: size)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
                throw ToolError.writeFailed(input.lastPathComponent)
            }
            context.beginPDFPage(nil)
            context.saveGState()
            page.draw(with: .cropBox, to: context) // includes form answers and notes
            context.restoreGState()
            for mark in marks {
                signature.draw(in: CGRect(x: mark.box.minX * size.width, y: (1 - mark.box.maxY) * size.height,
                                          width: mark.box.width * size.width, height: mark.box.height * size.height),
                               context: context)
            }
            context.endPDFPage()
            context.closePDF()
            guard let signed = PDFDocument(data: data as Data), let newPage = signed.page(at: 0) else {
                throw ToolError.writeFailed(input.lastPathComponent)
            }
            signedPages.append(signed)
            document.removePage(at: index)
            document.insert(newPage, at: index)
        }
        let output = OutputNaming.outputURL(for: input, suffix: "signed", pathExtension: "pdf", in: outputFolder)
        let written = withExtendedLifetime(signedPages) { document.write(to: output) }
        guard written else { throw ToolError.writeFailed(output.lastPathComponent) }
        return output
    }
}

// MARK: - Redact

/// One black box on a page.
public struct PDFRedaction: Equatable, Sendable {
    /// Zero-based.
    public var page: Int
    /// Normalized, origin top-left.
    public var box: CGRect

    public init(page: Int, box: CGRect) {
        self.page = page
        self.box = box
    }
}

extension PDFTools {
    /// Boxes over every place `words` appears. Capital letters don't matter. Scanned pages are read with on-device OCR.
    public static func findWords(_ words: String, in input: URL, progress: ((Double) -> Void)? = nil) throws -> [PDFRedaction] {
        let parts = words.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
        guard !parts.isEmpty else { throw ToolError.invalidInput("Type the words to black out first.") }
        // A name can be split over two lines, so any kind of space between the words counts.
        let regex = try NSRegularExpression(pattern: parts.joined(separator: #"\s+"#), options: .caseInsensitive)
        return try find(in: input, progress: progress) { text in
            regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
        }
    }

    /// Boxes over email addresses, phone and card numbers, IBANs, IP addresses and API keys.
    public static func findPrivateInfo(in input: URL, progress: ((Double) -> Void)? = nil) throws -> [PDFRedaction] {
        try find(in: input, progress: progress) { text in SensitiveDataDetector.matches(in: text).map(\.range) }
    }

    private static func find(in input: URL, progress: ((Double) -> Void)?,
                             matcher: (String) -> [Range<String.Index>]) throws -> [PDFRedaction] {
        let document = try open(input)
        var found: [PDFRedaction] = []
        for index in 0..<document.pageCount {
            if Task.isCancelled { throw ToolError.cancelled }
            guard let page = document.page(at: index) else { continue }
            let text = page.string ?? ""
            if text.filter({ !$0.isWhitespace }).count >= 20 {
                for range in matcher(text) {
                    guard let selection = page.selection(for: NSRange(range, in: text)) else { continue }
                    for line in selection.selectionsByLine() {
                        let rect = line.bounds(for: page)
                        guard rect.width > 0, rect.height > 0 else { continue }
                        found.append(PDFRedaction(page: index, box: normalizedPlace(of: rect.insetBy(dx: -1.5, dy: -1), on: page)))
                    }
                }
            } else if let image = render(page, dpi: 200) {
                // A picture of text (a scan).
                for observation in try TextRecognizer.observations(in: image, fast: false) {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    for range in matcher(candidate.string) {
                        let rect = (try? candidate.boundingBox(for: range))?.boundingBox ?? observation.boundingBox
                        found.append(PDFRedaction(page: index, box: TextRecognizer.topLeft(rect).insetBy(dx: -0.003, dy: -0.002)))
                    }
                }
            }
            progress?(Double(index + 1) / Double(document.pageCount))
        }
        return found
    }

    /// Saves a copy with black boxes that can't be removed. Every page becomes a picture, so there is no hidden
    /// text, note or old version left in the file to copy out from under a box.
    public static func redact(_ input: URL, boxes: [PDFRedaction], outputFolder: URL? = nil,
                              progress: ((Double) -> Void)? = nil) throws -> URL {
        guard !boxes.isEmpty else { throw ToolError.invalidInput("Black something out first.") }
        let document = try open(input)
        let output = OutputNaming.outputURL(for: input, suffix: "redacted", pathExtension: "pdf", in: outputFolder)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        let byPage = Dictionary(grouping: boxes, by: \.page)
        for index in 0..<document.pageCount {
            if Task.isCancelled { throw ToolError.cancelled }
            // Never skip a page quietly: a missing page or a missing box must stop the save.
            guard let page = document.page(at: index), let picture = render(page, dpi: 200),
                  let canvas = ImageFile.context(width: picture.width, height: picture.height) else {
                throw ToolError.unreadable("\(input.lastPathComponent), page \(index + 1)")
            }
            let width = CGFloat(picture.width), height = CGFloat(picture.height)
            canvas.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            canvas.setFillColor(CGColor(gray: 0, alpha: 1))
            for box in byPage[index] ?? [] {
                canvas.fill(CGRect(x: box.box.minX * width, y: (1 - box.box.maxY) * height,
                                   width: box.box.width * width, height: box.box.height * height).integral)
            }
            guard let covered = canvas.makeImage(),
                  let provider = CGDataProvider(data: try ImageProcessor.jpegData(covered, quality: 0.85) as CFData),
                  let jpeg = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
                throw ToolError.writeFailed(output.lastPathComponent)
            }
            var mediaBox = CGRect(origin: .zero, size: uprightSize(of: page))
            let boxData = Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size) as CFData
            context.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
            context.draw(jpeg, in: mediaBox)
            context.endPDFPage()
            progress?(Double(index + 1) / Double(document.pageCount))
        }
        context.closePDF()
        do {
            try (data as Data).write(to: output, options: .atomic)
        } catch {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        return output
    }
}
