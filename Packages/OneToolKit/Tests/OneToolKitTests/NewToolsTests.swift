import AVFoundation
import ImageIO
import PDFKit
import XCTest
@testable import OneToolKit

final class FitToSizeTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testImageFitsUnderTarget() async throws {
        let input = Fixtures.writeImage(Fixtures.makePhoto(width: 3000, height: 2000),
                                        to: folder.appendingPathComponent("big.png"), type: .png)
        let result = try await SizeFitter.fit(input, maxBytes: 200_000)
        XCTAssertTrue(result.metTarget)
        XCTAssertLessThanOrEqual(result.outputBytes, 200_000)
        XCTAssertEqual(result.output.lastPathComponent, "big-small.jpg")
        XCTAssertEqual(Fixtures.typeIdentifier(of: result.output), "public.jpeg")
    }

    func testImageKeepsFullSizeWhenTargetIsGenerous() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 800, height: 600),
                                        to: folder.appendingPathComponent("small.png"), type: .png)
        let result = try SizeFitter.fitImage(input, maxBytes: 5_000_000)
        XCTAssertEqual(Fixtures.pixelSize(of: result.output), CGSize(width: 800, height: 600))
    }

    func testTinyTargetShrinksPixelsToo() throws {
        let input = Fixtures.writeImage(Fixtures.makePhoto(width: 2000, height: 1500),
                                        to: folder.appendingPathComponent("photo.png"), type: .png)
        let result = try SizeFitter.fitImage(input, maxBytes: 40_000)
        XCTAssertTrue(result.metTarget)
        XCTAssertLessThanOrEqual(result.outputBytes, 40_000)
        let size = try XCTUnwrap(Fixtures.pixelSize(of: result.output))
        XCTAssertLessThan(size.width, 2000)
    }

    func testPDFFitsUnderTarget() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("scan.pdf"), pages: 3, withPhoto: true)
        let before = FileInfo.size(of: input)
        let target = before / 4
        let result = try SizeFitter.fitPDF(input, maxBytes: target)
        XCTAssertTrue(result.metTarget, "Got \(result.outputBytes) bytes for a \(target)-byte target")
        XCTAssertLessThanOrEqual(result.outputBytes, target)
        XCTAssertEqual(PDFTools.pageCount(of: result.output), 3)
    }

    func testPDFAlreadySmallIsCopied() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("tiny.pdf"), pages: 1)
        let result = try SizeFitter.fitPDF(input, maxBytes: 10_000_000)
        XCTAssertTrue(result.metTarget)
        XCTAssertEqual(result.outputBytes, result.inputBytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: input.path))
    }

    func testVideoStartingStepFollowsBitrate() {
        XCTAssertEqual(SizeFitter.firstVideoStep(maxBytes: 25_000_000, seconds: 10), 0)  // 20 Mbps
        XCTAssertEqual(SizeFitter.firstVideoStep(maxBytes: 25_000_000, seconds: 40), 1)  // 5 Mbps
        XCTAssertEqual(SizeFitter.firstVideoStep(maxBytes: 10_000_000, seconds: 600), 4) // 0.13 Mbps
        XCTAssertEqual(SizeFitter.firstVideoStep(maxBytes: 1, seconds: 0), 0)
    }

    func testUnknownFileIsRefused() async throws {
        let input = folder.appendingPathComponent("notes.txt")
        try "hello".write(to: input, atomically: true, encoding: .utf8)
        do {
            _ = try await SizeFitter.fit(input, maxBytes: 1000)
            XCTFail("Expected an error")
        } catch let error as ToolError {
            XCTAssertTrue(error.errorDescription?.contains("isn’t an image") == true)
        }
    }
}

final class PDFEditingTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testProtectThenUnlock() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 2)
        let locked = try PDFTools.protect(input, password: "s3cret")
        XCTAssertEqual(locked.lastPathComponent, "doc-locked.pdf")
        let lockedDocument = try XCTUnwrap(PDFDocument(url: locked))
        XCTAssertTrue(lockedDocument.isLocked)

        XCTAssertThrowsError(try PDFTools.unlock(locked, password: "wrong"))
        let unlocked = try PDFTools.unlock(locked, password: "s3cret")
        let open = try XCTUnwrap(PDFDocument(url: unlocked))
        XCTAssertFalse(open.isLocked)
        XCTAssertFalse(open.isEncrypted)
        XCTAssertEqual(open.pageCount, 2)
    }

    func testLockedPDFGivesHelpfulError() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 1)
        let locked = try PDFTools.protect(input, password: "pw")
        XCTAssertThrowsError(try PDFTools.split(locked, mode: .everyPage)) { error in
            XCTAssertTrue((error as? ToolError)?.errorDescription?.contains("Unlock PDF") == true)
        }
    }

    func testUnlockingAPlainPDFExplains() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("plain.pdf"), pages: 1)
        XCTAssertThrowsError(try PDFTools.unlock(input, password: "x")) { error in
            XCTAssertTrue((error as? ToolError)?.errorDescription?.contains("isn’t password-protected") == true)
        }
    }

    func testRotateSelectedPages() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 3)
        let output = try PDFTools.rotate(input, degrees: 90, pages: "2")
        let document = try XCTUnwrap(PDFDocument(url: output))
        XCTAssertEqual(document.page(at: 0)?.rotation, 0)
        XCTAssertEqual(document.page(at: 1)?.rotation, 90)
        XCTAssertEqual(document.page(at: 2)?.rotation, 0)

        let left = try PDFTools.rotate(input, degrees: -90)
        XCTAssertEqual(PDFDocument(url: left)?.page(at: 0)?.rotation, 270)
    }

    func testStampAddsPageNumbersAndWatermark() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 3)
        let output = try PDFTools.stamp(input, options: PDFStampOptions(watermark: "DRAFT", pageNumbers: .ofTotal))
        XCTAssertEqual(output.lastPathComponent, "doc-stamped.pdf")
        let document = try XCTUnwrap(PDFDocument(url: output))
        XCTAssertEqual(document.pageCount, 3)
        let second = document.page(at: 1)?.string ?? ""
        XCTAssertTrue(second.contains("2 / 3"), "Page text was: \(second)")
        XCTAssertTrue(second.contains("DRAFT"))
        XCTAssertEqual(document.page(at: 0)?.bounds(for: .mediaBox).size, CGSize(width: 595, height: 842))
    }

    func testStampKeepsRotatedPagesUpright() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 1)
        let rotated = try PDFTools.rotate(input, degrees: 90)
        let output = try PDFTools.stamp(rotated, options: PDFStampOptions(pageNumbers: .plain))
        let page = try XCTUnwrap(PDFDocument(url: output)?.page(at: 0))
        XCTAssertEqual(page.rotation, 0)
        XCTAssertEqual(page.bounds(for: .mediaBox).size, CGSize(width: 842, height: 595))
    }

    func testStampNeedsSomethingToAdd() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 1)
        XCTAssertThrowsError(try PDFTools.stamp(input, options: PDFStampOptions(watermark: "  ")))
    }

    func testPageNumberLabels() {
        XCTAssertEqual(PageNumberStyle.plain.label(page: 4, total: 9), "4")
        XCTAssertEqual(PageNumberStyle.ofTotal.label(page: 4, total: 9), "4 / 9")
        XCTAssertEqual(PageNumberStyle.pageOfTotal.label(page: 4, total: 9), "Page 4 of 9")
    }

    func testExtractTextFromTextPDF() throws {
        let input = Fixtures.writePDF(to: folder.appendingPathComponent("doc.pdf"), pages: 2)
        let numbered = try PDFTools.stamp(input, options: PDFStampOptions(pageNumbers: .pageOfTotal))
        let result = try PDFTools.extractText(numbered, readScans: false)
        XCTAssertEqual(result.output.pathExtension, "txt")
        let text = try String(contentsOf: result.output, encoding: .utf8)
        XCTAssertTrue(text.contains("Page 1 of 2"))
        XCTAssertTrue(text.contains("— Page 2 —"))
        XCTAssertEqual(result.scannedPages, 0)
    }

    func testExtractTextReadsScannedPages() throws {
        // A "scan": a PDF page that is only a picture of text.
        let picture = ScreenshotTests.textImage(width: 1400, height: 900, lines: [("Lecture notes on power", 64, 200)])
        let imageURL = Fixtures.writeImage(picture, to: folder.appendingPathComponent("scan.png"), type: .png)
        let pdf = folder.appendingPathComponent("scan.pdf")
        try PDFTools.combine([imageURL], pageSize: .a4, to: pdf)
        let result = try PDFTools.extractText(pdf, readScans: true)
        let text = try String(contentsOf: result.output, encoding: .utf8)
        XCTAssertEqual(result.scannedPages, 1)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("lecture notes"), "OCR text was: \(text)")
    }
}

final class MediaEditingTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testParseTimes() {
        XCTAssertEqual(MediaTime.parse("83"), 83)
        XCTAssertEqual(MediaTime.parse("1:23"), 83)
        XCTAssertEqual(MediaTime.parse("1:02:03"), 3723)
        XCTAssertEqual(MediaTime.parse(" 0:01.5 "), 1.5)
        XCTAssertEqual(MediaTime.parse("0:01,5"), 1.5)
        XCTAssertNil(MediaTime.parse(""))
        XCTAssertNil(MediaTime.parse("1:75"))
        XCTAssertNil(MediaTime.parse("abc"))
        XCTAssertNil(MediaTime.parse("-3"))
        XCTAssertNil(MediaTime.parse("1:2:3:4"))
    }

    func testFormatTimes() {
        XCTAssertEqual(MediaTime.format(83), "1:23")
        XCTAssertEqual(MediaTime.format(3723), "1:02:03")
        XCTAssertEqual(MediaTime.format(1.5), "0:01.5")
        XCTAssertEqual(MediaTime.format(.nan), "0:00")
    }

    func testTrimVideo() async throws {
        guard let input = await Fixtures.writeVideo(to: folder.appendingPathComponent("clip.mov"), seconds: 2) else {
            throw XCTSkip("This machine can’t encode test video.")
        }
        let output: URL
        do {
            output = try await MediaTools.trim(input, from: 0.5, to: 1.5)
        } catch {
            throw XCTSkip("Video export unavailable on this machine: \(error.localizedDescription)")
        }
        XCTAssertEqual(output.lastPathComponent, "clip-trimmed.mov")
        let duration = await MediaTools.duration(of: output)
        let seconds = try XCTUnwrap(duration)
        XCTAssertGreaterThan(seconds, 0.4)
        XCTAssertLessThan(seconds, 1.7)
    }

    func testTrimRejectsBadTimes() async throws {
        guard let input = await Fixtures.writeVideo(to: folder.appendingPathComponent("clip.mov"), seconds: 1) else {
            throw XCTSkip("This machine can’t encode test video.")
        }
        do {
            _ = try await MediaTools.trim(input, from: 5, to: nil)
            XCTFail("Expected an error")
        } catch let error as ToolError {
            XCTAssertTrue(error.errorDescription?.contains("start time") == true)
        }
    }

    func testVideoToGIF() async throws {
        guard let input = await Fixtures.writeVideo(to: folder.appendingPathComponent("clip.mov"), seconds: 1) else {
            throw XCTSkip("This machine can’t encode test video.")
        }
        var lastProgress = 0.0
        let output = try await MediaTools.makeGIF(input, options: GIFOptions(fps: 10, maxSize: 320)) { lastProgress = $0 }
        XCTAssertEqual(output.lastPathComponent, "clip.gif")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 10)
        let size = try XCTUnwrap(Fixtures.pixelSize(of: output))
        XCTAssertLessThanOrEqual(max(size.width, size.height), 320)
        XCTAssertEqual(lastProgress, 1)
    }
}

final class UtilityTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testQRCodeRoundTrip() throws {
        let url = folder.appendingPathComponent("code.png")
        try QRCode.write("https://example.com/notes?week=7", to: url, size: 600)
        let size = try XCTUnwrap(Fixtures.pixelSize(of: url))
        XCTAssertEqual(size.width, size.height)
        XCTAssertLessThanOrEqual(size.width, 600)
        let codes = try QRCode.read(url)
        XCTAssertEqual(codes.first?.payload, "https://example.com/notes?week=7")
        XCTAssertEqual(codes.first?.kind, "QR")
    }

    func testImageWithoutCodesReturnsNothing() throws {
        let url = Fixtures.writeImage(Fixtures.makeImage(width: 400, height: 300), to: folder.appendingPathComponent("plain.png"), type: .png)
        XCTAssertEqual(try QRCode.read(url), [])
    }

    func testEmptyQRTextIsRefused() {
        XCTAssertThrowsError(try QRCode.image(for: ""))
    }

    func testWiFiPayloadEscapesSpecialCharacters() {
        XCTAssertEqual(QRCode.wifiPayload(ssid: "Home;Net", password: "a:b\\c", security: .wpa),
                       "WIFI:T:WPA;S:Home\\;Net;P:a\\:b\\\\c;;")
        XCTAssertEqual(QRCode.wifiPayload(ssid: "Cafe", password: "ignored", security: .none, hidden: true),
                       "WIFI:T:nopass;S:Cafe;H:true;;")
    }

    func testChecksumsMatchKnownValues() throws {
        let url = folder.appendingPathComponent("abc.txt")
        try Data("abc".utf8).write(to: url)
        XCTAssertEqual(try Checksum.compute(url, algorithm: .sha256),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(try Checksum.compute(url, algorithm: .sha1), "a9993e364706816aba3e25717850c26c9cd0d89d")
        XCTAssertEqual(try Checksum.compute(url, algorithm: .md5), "900150983cd24fb0d6963f7d28e17f72")
        XCTAssertEqual(Checksum.compute(Data("abc".utf8), algorithm: .md5), "900150983cd24fb0d6963f7d28e17f72")
    }

    func testChecksumOfLargeFileStreams() throws {
        let url = folder.appendingPathComponent("big.bin")
        let data = Data((0..<9_000_000).map { UInt8($0 % 251) })
        try data.write(to: url)
        var progress: [Double] = []
        let streamed = try Checksum.compute(url, algorithm: .sha256) { progress.append($0) }
        XCTAssertEqual(streamed, Checksum.compute(data, algorithm: .sha256))
        XCTAssertEqual(progress.last, 1)
        XCTAssertGreaterThan(progress.count, 1)
    }

    func testChecksumComparisonIgnoresCaseAndSpaces() {
        XCTAssertTrue(Checksum.matches("  BA78 16bf ", "ba7816bf"))
        XCTAssertFalse(Checksum.matches("", "ba7816bf"))
        XCTAssertFalse(Checksum.matches("ba7816bg", "ba7816bf"))
    }
}
