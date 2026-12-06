import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import OneToolKit

final class ScreenshotTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    // MARK: Fixtures

    /// White image with black text lines; `y` is the top of each line in pixels from the top.
    static func textImage(width: Int = 1400, height: Int = 900, lines: [(String, CGFloat, CGFloat)]) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (text, size, top) in lines {
            let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0, green: 0, blue: 0, alpha: 1),
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            context.textPosition = CGPoint(x: 60, y: CGFloat(height) - top - CTFontGetAscent(font))
            CTLineDraw(line, context)
        }
        return context.makeImage()!
    }

    @discardableResult
    static func writeScreenshot(_ image: CGImage, to url: URL, markAsScreenshot: Bool = true) -> URL {
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = markAsScreenshot
            ? [kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "Screenshot"]] : [:]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        return url
    }

    static let reportLines: [(String, CGFloat, CGFloat)] = [
        ("Quarterly Report Q4", 64, 80),
        ("Revenue grew 24 percent compared to last year", 30, 220),
        ("Contact: jane.doe@example.com", 30, 320),
    ]

    // MARK: Text recognition

    func testRecognizesText() throws {
        let lines = try TextRecognizer.recognize(image: Self.textImage(lines: Self.reportLines))
        let text = TextRecognizer.plainText(lines).lowercased()
        XCTAssertTrue(text.contains("quarterly report"), "OCR text was: \(text)")
        XCTAssertTrue(text.contains("revenue"))
        XCTAssertTrue(text.contains("jane.doe@example.com"))
        // Reading order: the headline comes first.
        XCTAssertTrue(lines.first?.text.lowercased().contains("quarterly") == true)
    }

    // MARK: Naming

    func testNamerPicksHeadlineAndIgnoresMenuBar() {
        let lines = [
            RecognizedLine(text: "Safari File Edit View History", box: CGRect(x: 0.02, y: 0.0, width: 0.4, height: 0.02)),
            RecognizedLine(text: "Sun Dec 6 7:52 PM", box: CGRect(x: 0.85, y: 0.0, width: 0.12, height: 0.02)),
            RecognizedLine(text: "Quarterly Report Q4", box: CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.06)),
            RecognizedLine(text: "Revenue grew 24 percent compared to last year", box: CGRect(x: 0.1, y: 0.4, width: 0.6, height: 0.03)),
        ]
        XCTAssertEqual(ScreenshotNamer.suggestedTitle(from: lines), "Quarterly Report Q4")
    }

    func testNamerAddsContextToShortHeading() {
        let lines = [
            RecognizedLine(text: "Invoice", box: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.08)),
            RecognizedLine(text: "Acme Corporation Ltd", box: CGRect(x: 0.1, y: 0.25, width: 0.3, height: 0.03)),
        ]
        XCTAssertEqual(ScreenshotNamer.suggestedTitle(from: lines), "Invoice Acme Corporation Ltd")
    }

    func testNamerReturnsNilWithoutText() {
        XCTAssertNil(ScreenshotNamer.suggestedTitle(from: []))
        XCTAssertNil(ScreenshotNamer.suggestedTitle(from: [RecognizedLine(text: "12:30", box: .zero)]))
    }

    func testCleanTitleAndFileName() {
        XCTAssertEqual(ScreenshotNamer.cleanTitle("\"Login page error.\"\n"), "Login page error")
        XCTAssertEqual(ScreenshotNamer.sanitize("a/b:c"), "a-b-c")
        var components = DateComponents()
        components.year = 2026; components.month = 12; components.day = 6; components.hour = 19; components.minute = 52; components.second = 5
        let date = Calendar.current.date(from: components)!
        XCTAssertEqual(ScreenshotNamer.fileName(title: "Login Page", date: date, pathExtension: "png"), "Login Page (2026-12-06 19.52.05).png")
        XCTAssertEqual(ScreenshotNamer.fileName(title: nil, date: date, pathExtension: "png"), "Screenshot 2026-12-06 19.52.05.png")
    }

    func testSmartNamerIsSafeWhenUnavailable() async {
        // On machines without Apple Intelligence this must quietly return nil, never crash.
        if !SmartNamer.isAvailable {
            let title = await SmartNamer.title(forScreenText: "Quarterly Report")
            XCTAssertNil(title)
        }
        print("Apple Intelligence available on this Mac:", SmartNamer.isAvailable)
    }

    // MARK: Sensitive data

    func testFindsSensitiveText() {
        let text = "Mail jane.doe@example.com, card 4242 4242 4242 4242, IBAN GB82 WEST 1234 5698 7654 32, key sk-abcdefghijklmnop1234, server 192.168.1.10, call +1 415 555 2671"
        let kinds = Set(SensitiveDataDetector.matches(in: text).map { $0.kind })
        XCTAssertEqual(kinds, Set(SensitiveKind.allCases), "Found: \(SensitiveDataDetector.matches(in: text).map { "\($0.kind): \(text[$0.range])" })")
        let card = SensitiveDataDetector.matches(in: text).first { $0.kind == .card }.map { String(text[$0.range]) }
        XCTAssertEqual(card, "4242 4242 4242 4242")
    }

    func testRejectsNumbersThatAreNotCards() {
        XCTAssertFalse(SensitiveDataDetector.passesLuhn("1234 5678 9012 3456"))
        XCTAssertTrue(SensitiveDataDetector.passesLuhn("4242424242424242"))
        XCTAssertTrue(SensitiveDataDetector.isValidIBAN("GB82 WEST 1234 5698 7654 32"))
        XCTAssertFalse(SensitiveDataDetector.isValidIBAN("GB00 WEST 1234 5698 7654 32"))
        let kinds = SensitiveDataDetector.matches(in: "Order 1234 5678 9012 3456").map { $0.kind }
        XCTAssertFalse(kinds.contains(.card))
    }

    func testDetectsAndRedactsEmailInImage() throws {
        let image = Self.textImage(lines: Self.reportLines)
        let matches = try SensitiveDataDetector.detect(in: image)
        let email = try XCTUnwrap(matches.first { $0.kind == .email }, "Matches: \(matches)")
        // The email line starts ~320 px from the top of a 900 px image.
        XCTAssertEqual(email.box.midY, 340.0 / 900.0, accuracy: 0.06)

        let redacted = try XCTUnwrap(AnnotationRenderer.render(image, annotations: [
            Annotation(kind: .redact(.block), start: email.box.origin, end: CGPoint(x: email.box.maxX, y: email.box.maxY)),
        ]))
        let center = Fixtures.pixel(redacted, x: Int(email.box.midX * 1400), y: Int(email.box.midY * 900))
        XCTAssertEqual(center.r + center.g + center.b, 0, "Redacted area must be solid black")
        let after = TextRecognizer.plainText(try TextRecognizer.recognize(image: redacted))
        XCTAssertFalse(after.contains("jane.doe"), "Email must not be readable after redaction")
        XCTAssertTrue(after.lowercased().contains("quarterly"), "Other text stays")
    }

    func testPixelateRedactionHidesText() throws {
        let image = Self.textImage(lines: [("SECRET PASSWORD 12345", 48, 100)])
        let rect = CGRect(x: 0, y: 0.05, width: 1, height: 0.15)
        let rendered = try XCTUnwrap(AnnotationRenderer.render(image, annotations: [
            Annotation(kind: .redact(.pixelate), start: rect.origin, end: CGPoint(x: rect.maxX, y: rect.maxY)),
        ]))
        let text = TextRecognizer.plainText(try TextRecognizer.recognize(image: rendered))
        XCTAssertFalse(text.uppercased().contains("PASSWORD"), "Pixelated text must be unreadable, got: \(text)")
    }

    // MARK: Markup

    func testMarkupRendersAndExports() throws {
        let input = Self.writeScreenshot(Fixtures.makeImage(width: 800, height: 600), to: folder.appendingPathComponent("shot.png"))
        let annotations = [
            Annotation(kind: .rectangle, start: CGPoint(x: 0.5, y: 0.5), end: CGPoint(x: 0.9, y: 0.9), color: .green),
            Annotation(kind: .arrow, start: CGPoint(x: 0.1, y: 0.9), end: CGPoint(x: 0.4, y: 0.6), color: .red),
            Annotation(kind: .text("Look here"), start: CGPoint(x: 0.5, y: 0.1), end: CGPoint(x: 0.5, y: 0.1), color: .blue),
            Annotation(kind: .highlight, start: CGPoint(x: 0.0, y: 0.4), end: CGPoint(x: 0.3, y: 0.45), color: .yellow),
        ]
        let output = try AnnotationRenderer.export(input, annotations: annotations)
        XCTAssertEqual(output.lastPathComponent, "shot-markup.png")
        let image = try XCTUnwrap(Fixtures.loadImage(output))
        XCTAssertEqual(image.width, 800)
        // The green rectangle's left edge at x = 400 (+ half the stroke).
        let edge = Fixtures.pixel(image, x: 402, y: 420)
        XCTAssertGreaterThan(edge.g, 150)
        XCTAssertLessThan(edge.r, 120)
    }

    // MARK: Library

    func testDetectsScreenshotsByMetadataAndName() throws {
        let image = Fixtures.makeImage(width: 100, height: 100)
        let tagged = Self.writeScreenshot(image, to: folder.appendingPathComponent("random-name.png"))
        let plain = Self.writeScreenshot(image, to: folder.appendingPathComponent("holiday.png"), markAsScreenshot: false)
        let named = Self.writeScreenshot(image, to: folder.appendingPathComponent("Screenshot 2026-12-06 at 10.00.00.png"), markAsScreenshot: false)
        XCTAssertTrue(ScreenshotFolder.isScreenshot(tagged), "EXIF UserComment = Screenshot")
        XCTAssertFalse(ScreenshotFolder.isScreenshot(plain))
        XCTAssertTrue(ScreenshotFolder.isScreenshot(named))
        XCTAssertEqual(Set(ScreenshotFolder.screenshots(in: folder).map(\.lastPathComponent)),
                       ["random-name.png", "Screenshot 2026-12-06 at 10.00.00.png"])
    }

    func testProcessorNamesAndRenamesScreenshot() async throws {
        let input = Self.writeScreenshot(Self.textImage(lines: Self.reportLines),
                                         to: folder.appendingPathComponent("Screenshot 2026-12-06 at 10.00.00.png"))
        let record = try await ScreenshotProcessor.process(input, rename: true, useSmartNames: false)
        XCTAssertTrue(record.name.lowercased().hasPrefix("quarterly report"), "Got name: \(record.name)")
        XCTAssertTrue(record.name.hasSuffix(").png"))
        XCTAssertTrue(record.renamed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: record.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: input.path), "Renamed, not copied")
        XCTAssertTrue(record.text.contains("jane.doe@example.com"))
    }

    func testSearchMatchesNameAndText() {
        let now = Date()
        let records = [
            ScreenshotRecord(path: "/s/Quarterly Report.png", text: "Revenue grew", title: nil, created: now, renamed: true),
            ScreenshotRecord(path: "/s/Login Error.png", text: "Café password incorrect", title: nil, created: now, renamed: true),
            ScreenshotRecord(path: "/s/Flight.png", text: "Boarding pass report", title: nil, created: now.addingTimeInterval(-60), renamed: true),
        ]
        XCTAssertEqual(ScreenshotSearch.filter(records, query: "cafe PASSWORD").map(\.name), ["Login Error.png"])
        XCTAssertEqual(ScreenshotSearch.filter(records, query: "report").map(\.name), ["Quarterly Report.png", "Flight.png"],
                       "Name matches rank above text matches")
        XCTAssertEqual(ScreenshotSearch.filter(records, query: "  ").count, 3)
        XCTAssertTrue(ScreenshotSearch.filter(records, query: "nothing here").isEmpty)
    }

    func testIndexStoreRoundTrip() throws {
        let store = ScreenshotIndexStore(fileURL: folder.appendingPathComponent("sub/index.json"))
        XCTAssertEqual(store.load(), [])
        let records = [ScreenshotRecord(path: "/a.png", text: "hi", title: "A", created: Date(timeIntervalSince1970: 1_800_000_000), renamed: false)]
        try store.save(records)
        XCTAssertEqual(store.load(), records)
    }

    func testDesktopCleanupMovesScreenshotsAndUndoes() throws {
        let desktop = folder.appendingPathComponent("Desktop", isDirectory: true)
        let library = folder.appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        let image = Fixtures.makeImage(width: 50, height: 50)
        Self.writeScreenshot(image, to: desktop.appendingPathComponent("Screenshot 1.png"))
        Self.writeScreenshot(image, to: desktop.appendingPathComponent("Screenshot 2.png"))
        try Data("notes".utf8).write(to: desktop.appendingPathComponent("notes.txt"))

        let plan = DesktopCleanup.plan(from: desktop, to: library)
        XCTAssertEqual(plan.count, 2)
        let done = try DesktopCleanup.apply(plan)
        XCTAssertEqual(done.count, 2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: desktop.path), ["notes.txt"])
        for move in done {
            XCTAssertTrue(FileManager.default.fileExists(atPath: move.to))
            XCTAssertNotNil(move.to.range(of: #"/Library/\d{4}-\d{2}/Screenshot \d\.png$"#, options: .regularExpression))
        }
        XCTAssertEqual(try DesktopCleanup.undo(done), 2)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: desktop.path)), ["notes.txt", "Screenshot 1.png", "Screenshot 2.png"])
    }
}
