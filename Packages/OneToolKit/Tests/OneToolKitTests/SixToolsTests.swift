import CoreText
import PDFKit
import XCTest
@testable import OneToolKit

/// Organize, Sign and Redact PDF, Join Images, Batch Rename and Find Duplicates.
final class SixToolsTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    /// One page per text, drawn near the top.
    private func textPDF(_ name: String, _ pages: [String], rotation: Int = 0) throws -> URL {
        let url = folder.appendingPathComponent(name)
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let context = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, nil))
        for text in pages {
            context.beginPDFPage(nil)
            for (row, line) in text.split(separator: "\n").enumerated() {
                context.textPosition = CGPoint(x: 72, y: 742 - CGFloat(row) * 30)
                CTLineDraw(PDFTools.textLine(String(line), fontSize: 18, bold: false, color: CGColor(gray: 0, alpha: 1)), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        if rotation != 0 {
            let document = try XCTUnwrap(PDFDocument(url: url))
            for index in 0..<document.pageCount { document.page(at: index)?.rotation = rotation }
            XCTAssertTrue(document.write(to: url))
        }
        return url
    }

    private func text(_ url: URL, page: Int) -> String { PDFDocument(url: url)?.page(at: page)?.string ?? "" }

    /// The darkest pixel value inside a normalized box.
    private func isBlack(_ image: CGImage, at point: CGPoint) -> Bool {
        let pixel = Fixtures.pixel(image, x: Int(point.x * CGFloat(image.width)), y: Int(point.y * CGFloat(image.height)))
        return pixel.r < 25 && pixel.g < 25 && pixel.b < 25
    }

    // MARK: Organize

    func testOrganizeReordersDeletesAndTurns() throws {
        let input = try textPDF("Notes.pdf", ["First page", "Second page", "Third page"])
        let before = try Data(contentsOf: input)
        let output = try PDFTools.organize(input, pages: [PDFPagePlan(page: 2), PDFPagePlan(page: 0, turn: 90)])
        XCTAssertEqual(output.lastPathComponent, "Notes-organized.pdf")
        let result = try XCTUnwrap(PDFDocument(url: output))
        XCTAssertEqual(result.pageCount, 2)
        XCTAssertTrue(text(output, page: 0).contains("Third"))
        XCTAssertTrue(text(output, page: 1).contains("First"))
        XCTAssertEqual(result.page(at: 1)?.rotation, 90)
        XCTAssertEqual(try Data(contentsOf: input), before, "The original never changes")
        XCTAssertThrowsError(try PDFTools.organize(input, pages: []))
        XCTAssertThrowsError(try PDFTools.organize(input, pages: [PDFPagePlan(page: 9)]))
    }

    // MARK: Sign

    private let strokes = [[CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 50), CGPoint(x: 0, y: 50), CGPoint(x: 0, y: 0)]]

    func testSignLandsWhereYouPutItAndKeepsText() throws {
        for rotation in [0, 90, 180, 270] {
            let input = try textPDF("Contract \(rotation).pdf", ["Please sign this contract", "Second page"], rotation: rotation)
            let signature = try XCTUnwrap(PDFSignature(strokes: strokes, penWidth: 12))
            let box = CGRect(x: 0.5, y: 0.7, width: 0.3, height: 0.1)
            let output = try PDFTools.sign(input, signature: signature, places: [PDFSignaturePlace(page: 0, box: box)])
            XCTAssertEqual(PDFDocument(url: output)?.pageCount, 2)
            XCTAssertTrue(text(output, page: 0).contains("Please sign"), "Text stays text")
            XCTAssertTrue(text(output, page: 1).contains("Second page"))

            let was = try PDFTools.pageImage(input, page: 0, maxPixels: 1000)
            let now = try PDFTools.pageImage(output, page: 0, maxPixels: 1000)
            XCTAssertEqual([was.width, was.height], [now.width, now.height])
            // Ink appears inside the box, and nothing outside it moves.
            var inside = 0, outside = 0
            for y in stride(from: 0, to: was.height, by: 10) {
                for x in stride(from: 0, to: was.width, by: 10) {
                    let a = Fixtures.pixel(was, x: x, y: y), b = Fixtures.pixel(now, x: x, y: y)
                    guard abs(a.r - b.r) > 100 else { continue }
                    let point = CGPoint(x: Double(x) / Double(was.width), y: Double(y) / Double(was.height))
                    if box.insetBy(dx: -0.01, dy: -0.01).contains(point) { inside += 1 } else { outside += 1 }
                }
            }
            XCTAssertGreaterThan(inside, 5, "rotation \(rotation)")
            XCTAssertEqual(outside, 0, "rotation \(rotation)")
        }
    }

    func testSigningKeepsFormAnswers() throws {
        let input = try textPDF("Form.pdf", ["Your name is below this line"])
        let document = try XCTUnwrap(PDFDocument(url: input))
        let field = PDFAnnotation(bounds: CGRect(x: 72, y: 400, width: 300, height: 30), forType: .widget, withProperties: nil)
        field.widgetFieldType = .text
        field.fieldName = "name"
        field.font = NSFont.systemFont(ofSize: 18)
        field.widgetStringValue = "Maria Example"
        document.page(at: 0)?.addAnnotation(field)
        XCTAssertTrue(document.write(to: input))

        let signature = try XCTUnwrap(PDFSignature(name: "Maria Example"))
        let output = try PDFTools.sign(input, signature: signature,
                                       places: [PDFSignaturePlace(page: 0, box: CGRect(x: 0.1, y: 0.8, width: 0.3, height: 0.05))])
        let read = TextRecognizer.plainText(try TextRecognizer.recognize(image: PDFTools.pageImage(output, page: 0, maxPixels: 2000)))
        XCTAssertTrue(read.contains("Maria Example"), read)
    }

    func testEmptySignaturesAreRefused() {
        XCTAssertNil(PDFSignature(strokes: []))
        XCTAssertNil(PDFSignature(strokes: [[CGPoint(x: 5, y: 5)]]), "A single dot is a slip, not a signature")
        XCTAssertNil(PDFSignature(name: "  "))
        XCTAssertNotNil(PDFSignature(name: "Ada")?.image(width: 200))
    }

    // MARK: Redact

    func testRedactRemovesTheWordsForGood() throws {
        for rotation in [0, 90, 180, 270] {
            let input = try textPDF("Letter \(rotation).pdf", ["Dear John Smith, hello\nYour code is ZEBRA42", "Nothing here about JOHN\nsmith at all"], rotation: rotation)
            let boxes = try PDFTools.findWords("john smith", in: input)
            XCTAssertEqual(Set(boxes.map(\.page)), [0, 1], "Also finds a name split over two lines")
            let output = try PDFTools.redact(input, boxes: boxes)
            XCTAssertEqual(PDFDocument(url: output)?.pageCount, 2)
            XCTAssertEqual(text(output, page: 0).trimmingCharacters(in: .whitespacesAndNewlines), "", "No hidden text is left")

            let page = try PDFTools.pageImage(output, page: 0, maxPixels: 2000)
            let first = try XCTUnwrap(boxes.first { $0.page == 0 })
            XCTAssertTrue(isBlack(page, at: CGPoint(x: first.box.midX, y: first.box.midY)), "rotation \(rotation)")
            if rotation == 0 {
                let read = TextRecognizer.plainText(try TextRecognizer.recognize(image: page))
                XCTAssertFalse(read.contains("Smith"), read)
                XCTAssertTrue(read.contains("Dear"), read)
                XCTAssertTrue(read.contains("ZEBRA42"), read)
            }
        }
    }

    func testFindsPrivateInfoInTextAndScans() throws {
        let input = try textPDF("Info.pdf", ["Write to maria@example.com for more information"])
        XCTAssertEqual(try PDFTools.findPrivateInfo(in: input).count, 1)

        // The same page as a picture.
        let scan = folder.appendingPathComponent("Scan.pdf")
        try PDFTools.rasterize(try PDFTools.open(input), dpi: 200, quality: 0.9, to: scan)
        XCTAssertEqual(text(scan, page: 0).trimmingCharacters(in: .whitespacesAndNewlines), "")
        let found = try PDFTools.findPrivateInfo(in: scan)
        XCTAssertEqual(found.count, 1)
        let output = try PDFTools.redact(scan, boxes: found)
        let read = TextRecognizer.plainText(try TextRecognizer.recognize(image: PDFTools.pageImage(output, page: 0, maxPixels: 2000)))
        XCTAssertFalse(read.contains("maria"), read)
        XCTAssertTrue(read.contains("Write"), read)
    }

    func testRedactNeedsSomethingToHide() throws {
        let input = try textPDF("Plain.pdf", ["Just a plain page with words"])
        XCTAssertThrowsError(try PDFTools.redact(input, boxes: []))
        XCTAssertThrowsError(try PDFTools.findWords("  ", in: input))
        XCTAssertEqual(try PDFTools.findWords("a.b*c", in: input), [], "Symbols are plain letters, not patterns")
    }

    // MARK: Join images

    func testJoinImages() throws {
        let a = Fixtures.writeImage(Fixtures.makeImage(width: 400, height: 200), to: folder.appendingPathComponent("a.png"), type: .png)
        let b = Fixtures.writeImage(Fixtures.makeImage(width: 100, height: 100), to: folder.appendingPathComponent("b.jpg"), type: .jpeg)
        let side = try ImageJoiner.join([a, b], direction: .sideBySide)
        XCTAssertEqual(side.lastPathComponent, "Joined.png")
        XCTAssertEqual(Fixtures.pixelSize(of: side), CGSize(width: 600, height: 200))
        let stacked = try ImageJoiner.join([a, b], direction: .stacked, gap: 0.1)
        XCTAssertEqual(Fixtures.pixelSize(of: stacked), CGSize(width: 400, height: 640))
        // The first image is on top: its red corner is top-left, then white in the gap, then the second red corner.
        let image = try XCTUnwrap(Fixtures.loadImage(stacked))
        XCTAssertGreaterThan(Fixtures.pixel(image, x: 10, y: 10).r, 240)
        XCTAssertEqual(Fixtures.pixel(image, x: 200, y: 220).g, 255)
        let corner = Fixtures.pixel(image, x: 20, y: 260)
        XCTAssertGreaterThan(corner.r, 230)
        XCTAssertLessThan(corner.g, 40)
        let photos = try ImageJoiner.join([b, b], direction: .sideBySide)
        XCTAssertEqual(photos.pathExtension, "jpg")
        XCTAssertThrowsError(try ImageJoiner.join([a], direction: .stacked))
    }

    // MARK: Batch rename

    private func file(_ name: String, _ contents: String = "x") throws -> URL {
        let url = folder.appendingPathComponent(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

    func testRenameRules() throws {
        let files = [try file("IMG_1.jpg"), try file("img_2.JPG"), try file("notes")]
        func plan(_ rule: RenameRule) -> [String] { FileRenamer.plan(files, rule: rule).map(\.to.lastPathComponent) }
        XCTAssertEqual(plan(.numbered(name: "Holiday", start: 9)), ["Holiday 09.jpg", "Holiday 10.JPG", "Holiday 11"])
        XCTAssertEqual(plan(.replace(find: "img_", with: "Photo ")), ["Photo 1.jpg", "Photo 2.JPG", "notes"])
        XCTAssertEqual(plan(.add(before: "A/B ", after: "!")), ["A-B IMG_1!.jpg", "A-B img_2!.JPG", "A-B notes!"])
        XCTAssertTrue(plan(.date)[0].range(of: #"^\d{4}-\d\d-\d\d IMG_1\.jpg$"#, options: .regularExpression) != nil)
        XCTAssertEqual(plan(.replace(find: "IMG_1", with: "")), ["IMG_1.jpg", "img_2.JPG", "notes"], "Never an empty name")
    }

    func testRenameNeverOverwritesAndUndoes() throws {
        let a = try file("a.txt", "A"), b = try file("b.txt", "B")
        _ = try file("new 01.txt", "outsider")
        let plan = FileRenamer.plan([a, b], rule: .numbered(name: "new", start: 1))
        XCTAssertEqual(plan.map(\.to.lastPathComponent), ["new 01 2.txt", "new 02.txt"])
        let done = try FileRenamer.apply(plan)
        XCTAssertEqual(try names(), ["new 01 2.txt", "new 01.txt", "new 02.txt"])
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("new 01.txt"), encoding: .utf8), "outsider")
        try FileRenamer.undo(done)
        XCTAssertEqual(try names(), ["a.txt", "b.txt", "new 01.txt"])
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "A")
    }

    func testRenameCanSwapNamesAndChangeCapitals() throws {
        let one = try file("P 01.txt", "one"), two = try file("P 02.txt", "two")
        try FileRenamer.apply(FileRenamer.plan([two, one], rule: .numbered(name: "P", start: 1)))
        XCTAssertEqual(try String(contentsOf: one, encoding: .utf8), "two")
        XCTAssertEqual(try String(contentsOf: two, encoding: .utf8), "one")
        try FileRenamer.apply(FileRenamer.plan([one], rule: .replace(find: "p", with: "p")))
        XCTAssertEqual(try names(), ["P 02.txt", "p 01.txt"])
    }

    func testRenameRollsBackWhenOneFails() throws {
        let a = try file("a.txt"), b = try file("b.txt")
        let tooLong = String(repeating: "x", count: 300)
        let items = [RenameItem(from: a, to: folder.appendingPathComponent("fine.txt")),
                     RenameItem(from: b, to: folder.appendingPathComponent(tooLong))]
        XCTAssertThrowsError(try FileRenamer.apply(items))
        XCTAssertEqual(try names(), ["a.txt", "b.txt"])
    }

    // MARK: Duplicates

    func testFindDuplicates() throws {
        let sub = folder.appendingPathComponent("Sub", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let big = String(repeating: "same start ", count: 5000)
        let original = try file("photo.txt", big + "1")
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: original.path)
        let copy = try file("Sub/other name.txt", big + "1")
        _ = try file("near miss.txt", big + "2") // same size, same start, different end
        _ = try file("empty 1.txt", "")
        _ = try file("empty 2.txt", "")
        try FileManager.default.linkItem(at: original, to: folder.appendingPathComponent("hard link.txt"))

        let groups = try DuplicateFinder.find(in: [folder, copy])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].files.count, 2, "A hard link, or a file listed twice, is not an extra copy")
        XCTAssertTrue(groups[0].files.contains { $0.lastPathComponent == "other name.txt" })
        XCTAssertEqual(groups[0].bytes, Int64(big.utf8.count + 1))
        XCTAssertNotEqual(groups[0].files[0].lastPathComponent, "other name.txt", "The oldest comes first")
    }

    func testBinOnlyTakesFilesThatAreStillTheSame() throws {
        let original = try file("keep.txt", "same"), changed = try file("changed.txt", "different now")
        let result = DuplicateFinder.moveToBin([changed, original], keeping: original)
        XCTAssertEqual(result.moved, [])
        XCTAssertEqual(result.skipped.count, 2)
        XCTAssertEqual(try names(), ["changed.txt", "keep.txt"])
    }
}
