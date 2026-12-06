import PDFKit
import XCTest
@testable import OneToolKit

final class PDFTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testMergePDFsAndImagesInOrder() throws {
        let a = Fixtures.writePDF(to: folder.appendingPathComponent("a.pdf"), pages: 2)
        let photo = Fixtures.writeImage(Fixtures.makeImage(width: 1200, height: 800, alpha: true),
                                        to: folder.appendingPathComponent("photo.png"), type: .png)
        let b = Fixtures.writePDF(to: folder.appendingPathComponent("b.pdf"), pages: 3)
        let output = folder.appendingPathComponent("Merged.pdf")
        try PDFTools.combine([a, photo, b], to: output)
        let merged = try XCTUnwrap(PDFDocument(url: output))
        XCTAssertEqual(merged.pageCount, 6)
        // The image page keeps the image's landscape shape.
        let imagePage = try XCTUnwrap(merged.page(at: 2)).bounds(for: .mediaBox)
        XCTAssertGreaterThan(imagePage.width, imagePage.height)
    }

    func testImagesToA4() throws {
        let portrait = Fixtures.writeImage(Fixtures.makeImage(width: 600, height: 900),
                                           to: folder.appendingPathComponent("1.jpg"), type: .jpeg)
        let landscape = Fixtures.writeImage(Fixtures.makeImage(width: 900, height: 600),
                                            to: folder.appendingPathComponent("2.jpg"), type: .jpeg)
        let output = folder.appendingPathComponent("Scans.pdf")
        try PDFTools.combine([portrait, landscape], pageSize: .a4, to: output)
        let document = try XCTUnwrap(PDFDocument(url: output))
        XCTAssertEqual(document.pageCount, 2)
        XCTAssertEqual(document.page(at: 0)?.bounds(for: .mediaBox).size, CGSize(width: 595, height: 842))
        XCTAssertEqual(document.page(at: 1)?.bounds(for: .mediaBox).size, CGSize(width: 842, height: 595))
    }

    func testSplitEveryPageIntoFolder() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Lecture.pdf"), pages: 4)
        let outputs = try PDFTools.split(input, mode: .everyPage)
        XCTAssertEqual(outputs.count, 4)
        XCTAssertEqual(outputs.first?.deletingLastPathComponent().lastPathComponent, "Lecture (split)")
        XCTAssertEqual(outputs.map(\.lastPathComponent), ["Lecture p1.pdf", "Lecture p2.pdf", "Lecture p3.pdf", "Lecture p4.pdf"])
        for url in outputs { XCTAssertEqual(PDFDocument(url: url)?.pageCount, 1) }
    }

    func testSplitEveryNPagesAndRanges() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Book.pdf"), pages: 7)
        let chunks = try PDFTools.split(input, mode: .everyNPages(3))
        XCTAssertEqual(chunks.compactMap { PDFDocument(url: $0)?.pageCount }, [3, 3, 1])
        let ranges = try PDFTools.split(input, mode: .ranges("1-2, 6-"))
        XCTAssertEqual(ranges.compactMap { PDFDocument(url: $0)?.pageCount }, [2, 2])
        let single = try PDFTools.split(input, mode: .ranges("5"))
        XCTAssertEqual(single.count, 1)
        XCTAssertEqual(single[0].deletingLastPathComponent().standardizedFileURL, folder.standardizedFileURL,
                       "A single result goes next to the original, not in a folder")
    }

    func testExtractPages() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Notes.pdf"), pages: 10)
        let output = try PDFTools.extractPages(input, pages: "2-4, 9")
        XCTAssertEqual(PDFDocument(url: output)?.pageCount, 4)
        XCTAssertThrowsError(try PDFTools.extractPages(input, pages: "12"))
    }

    func testStrongCompressionShrinksPhotoPDF() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Photos.pdf"), pages: 3, withPhoto: true)
        let result = try PDFTools.compress(input, level: .strong)
        let output = try XCTUnwrap(result.output, "Strong compression should beat a PDF full of uncompressed photos")
        XCTAssertLessThan(result.outputBytes, result.inputBytes)
        let document = try XCTUnwrap(PDFDocument(url: output))
        XCTAssertEqual(document.pageCount, 3)
        XCTAssertEqual(document.page(at: 0)?.bounds(for: .mediaBox).size.width ?? 0, 595, accuracy: 1)
        print("PDF strong:", FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))
    }

    func testLightCompressionProducesValidPDFOrKeepsOriginal() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Doc.pdf"), pages: 2, withPhoto: true)
        let result = try PDFTools.compress(input, level: .light)
        if let output = result.output {
            XCTAssertEqual(PDFDocument(url: output)?.pageCount, 2)
            print("PDF light:", FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))
        } else {
            print("PDF light: original kept (already optimal)")
        }
    }

    func testExportPagesAsImages() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Slides.pdf"), pages: 3)
        let outputs = try PDFTools.exportPages(input, format: .png, dpi: 144)
        XCTAssertEqual(outputs.count, 3)
        XCTAssertEqual(outputs.first?.lastPathComponent, "Slides 1.png")
        XCTAssertEqual(Fixtures.pixelSize(of: outputs[0]), CGSize(width: 1190, height: 1684))
    }

    func testRenderRespectsPageRotation() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Rotated.pdf"), pages: 1)
        let document = try XCTUnwrap(PDFDocument(url: input))
        let page = try XCTUnwrap(document.page(at: 0))
        page.rotation = 90
        let image = try XCTUnwrap(PDFTools.render(page, dpi: 72))
        XCTAssertEqual(image.width, 842)
        XCTAssertEqual(image.height, 595)
    }

    func testLockedPDFGivesFriendlyError() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("Secret.pdf"), pages: 1)
        let document = try XCTUnwrap(PDFDocument(url: input))
        let locked = folder.appendingPathComponent("Locked.pdf")
        XCTAssertTrue(document.write(to: locked, withOptions: [.userPasswordOption: "pw", .ownerPasswordOption: "pw"]))
        XCTAssertThrowsError(try PDFTools.split(locked, mode: .everyPage)) { error in
            XCTAssertTrue((error as? ToolError)?.errorDescription?.contains("password") == true)
        }
    }
}
