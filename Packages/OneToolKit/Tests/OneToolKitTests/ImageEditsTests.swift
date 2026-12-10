import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import OneToolKit

final class ImageEditsTests: XCTestCase {
    func testTurnsRightAndKeepsTheFormat() throws {
        let folder = try Fixtures.makeTempFolder()
        // The red square sits in the top-left corner.
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 200, height: 100), to: folder.appendingPathComponent("pic.png"), type: .png)
        let output = try ImageRotator.rotate(input, turn: .right)
        XCTAssertEqual(output.lastPathComponent, "pic-rotated.png")
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 100, height: 200))
        let image = try XCTUnwrap(Fixtures.loadImage(output))
        // Turned right, the top-left corner moves to the top-right.
        XCTAssertEqual(Fixtures.pixel(image, x: 95, y: 5).r, 255)
        XCTAssertNotEqual(Fixtures.pixel(image, x: 5, y: 5).r, 255)
    }

    func testMirrorKeepsTheSize() throws {
        let image = Fixtures.makeImage(width: 120, height: 80)
        let mirrored = try XCTUnwrap(ImageRotator.render(image, turn: .flipSideways))
        XCTAssertEqual(mirrored.width, 120)
        XCTAssertEqual(mirrored.height, 80)
    }

    func testWatermarkMakesANewFileAndNeedsWords() throws {
        let folder = try Fixtures.makeTempFolder()
        let input = Fixtures.writeImage(Fixtures.makePhoto(width: 400, height: 300), to: folder.appendingPathComponent("photo.jpg"),
                                        type: .jpeg, exif: true)
        for place in WatermarkPlace.allCases {
            let output = try ImageWatermarker.watermark(input, text: "© Adam", place: place, opacity: 0.6)
            XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 400, height: 300))
            XCTAssertEqual(Fixtures.typeIdentifier(of: output), UTType.jpeg.identifier)
            XCTAssertNil(Fixtures.properties(of: output)[kCGImagePropertyGPSDictionary], "the location must not be kept")
        }
        XCTAssertThrowsError(try ImageWatermarker.watermark(input, text: "  ", place: .center, opacity: 0.5))
    }

    func testNoFacesGivesAClearMessage() throws {
        let folder = try Fixtures.makeTempFolder()
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 200, height: 200), to: folder.appendingPathComponent("wall.png"), type: .png)
        XCTAssertThrowsError(try FaceBlurrer.blurFaces(input)) { error in
            XCTAssertTrue(error.localizedDescription.contains("No faces"))
        }
    }

    func testMakesALoopingGIFFromImages() throws {
        let folder = try Fixtures.makeTempFolder()
        let a = Fixtures.writeImage(Fixtures.makeImage(width: 400, height: 200), to: folder.appendingPathComponent("a.png"), type: .png)
        let b = Fixtures.writeImage(Fixtures.makeImage(width: 100, height: 300), to: folder.appendingPathComponent("b.jpg"), type: .jpeg)
        let output = folder.appendingPathComponent("Animation.gif")
        try GIFMaker.makeGIF([a, b, a], secondsPerImage: 0.5, maxSize: 200, to: output)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), 3)
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 200, height: 100))
        XCTAssertThrowsError(try GIFMaker.makeGIF([a], secondsPerImage: 1, maxSize: 200, to: folder.appendingPathComponent("one.gif")))
    }
}
