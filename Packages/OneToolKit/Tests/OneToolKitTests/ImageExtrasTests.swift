import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import XCTest
@testable import OneToolKit

final class ImageExtrasTests: XCTestCase {
    func testRemovesLocationAndInfoWithoutTouchingPixels() throws {
        let folder = try Fixtures.makeTempFolder()
        let input = Fixtures.writeImage(Fixtures.makePhoto(width: 400, height: 300), to: folder.appendingPathComponent("trip.jpg"),
                                        type: .jpeg, orientation: 6, exif: true)
        XCTAssertTrue(PhotoInfoRemover.info(in: input).contains("location"))
        let before = try Data(contentsOf: input)

        let onlyLocation = try PhotoInfoRemover.clean(input, mode: .locationOnly)
        XCTAssertFalse(PhotoInfoRemover.info(in: onlyLocation).contains("location"))

        let clean = try PhotoInfoRemover.clean(input)
        XCTAssertEqual(clean.lastPathComponent, "trip-clean 2.jpg") // the first clean copy took "trip-clean.jpg"
        XCTAssertEqual(PhotoInfoRemover.info(in: clean), [])
        let exif = Fixtures.properties(of: clean)[kCGImagePropertyExifDictionary] as? [CFString: Any]
        XCTAssertNil(exif?[kCGImagePropertyExifUserComment])
        // Still the right way up, and the original is untouched.
        XCTAssertEqual(ImageProcessor.uprightPixelSize(of: clean), CGSize(width: 300, height: 400))
        XCTAssertEqual(try Data(contentsOf: input), before)
    }

    func testFramesAScreenshot() throws {
        let folder = try Fixtures.makeTempFolder()
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 200, height: 100), to: folder.appendingPathComponent("shot.png"), type: .png)
        let style = FrameStyle(start: .blue, end: .green, padding: 0.1)
        let output = try ScreenshotFramer.frame(input, style: style)
        XCTAssertEqual(output.lastPathComponent, "shot-framed.png")
        // 10% of the longer side (20 px) on every edge.
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 240, height: 140))
        // The corner is background, not screenshot.
        let framed = try XCTUnwrap(Fixtures.loadImage(output))
        let corner = Fixtures.pixel(framed, x: 1, y: 1)
        XCTAssertLessThan(corner.r, 60)
    }

    func testConvertsToAVIFWhenThisMacCan() throws {
        try XCTSkipUnless(ImageFormat.writable.contains(.avif), "This Mac can’t save AVIF.")
        let folder = try Fixtures.makeTempFolder()
        let input = Fixtures.writeImage(Fixtures.makePhoto(width: 300, height: 200), to: folder.appendingPathComponent("p.png"), type: .png)
        let result = try ImageProcessor.process(input, options: ImageOptions(format: .avif))
        XCTAssertEqual(result.output?.pathExtension, "avif")
        XCTAssertEqual(Fixtures.typeIdentifier(of: try XCTUnwrap(result.output)), "public.avif")
    }

    func testBackgroundRemovalSavesPNGOrExplains() throws {
        let folder = try Fixtures.makeTempFolder()
        let input = Fixtures.writeImage(Fixtures.makePhoto(width: 300, height: 200), to: folder.appendingPathComponent("p.jpg"), type: .jpeg)
        // A noise picture has no clear subject: either a cut-out or a plain message, never a crash.
        do {
            let output = try BackgroundRemover.removeBackground(input)
            XCTAssertEqual(output.pathExtension, "png")
        } catch let error as ToolError {
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }
    }
}
