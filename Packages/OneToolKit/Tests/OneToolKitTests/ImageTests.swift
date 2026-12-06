import XCTest
import UniformTypeIdentifiers
@testable import OneToolKit

final class ImageTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testWritableFormatsIncludeBasics() {
        XCTAssertTrue(ImageFormat.writable.contains(.jpeg))
        XCTAssertTrue(ImageFormat.writable.contains(.png))
        print("Writable image formats on this Mac:", ImageFormat.writable.map(\.displayName))
    }

    func testConvertPNGToJPEGFlattensTransparencyOnWhite() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 400, height: 300, alpha: true),
                                        to: folder.appendingPathComponent("logo.png"), type: .png)
        let result = try ImageProcessor.process(input, options: ImageOptions(format: .jpeg, quality: 0.9))
        let output = try XCTUnwrap(result.output)
        XCTAssertEqual(output.lastPathComponent, "logo.jpg")
        XCTAssertEqual(Fixtures.typeIdentifier(of: output), UTType.jpeg.identifier)
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 400, height: 300))
        // Transparent areas must become light, not black.
        let image = try XCTUnwrap(Fixtures.loadImage(output))
        let p = Fixtures.pixel(image, x: 100, y: 150)
        XCTAssertGreaterThan(p.r + p.g + p.b, 300, "Transparent pixels should be flattened on white")
    }

    func testConvertToEveryWritableFormat() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 320, height: 200),
                                        to: folder.appendingPathComponent("source.png"), type: .png)
        for format in ImageFormat.writable {
            let result = try ImageProcessor.process(input, options: ImageOptions(format: format, outputSuffix: format.rawValue))
            let output = try XCTUnwrap(result.output, "\(format)")
            XCTAssertEqual(output.pathExtension, format.fileExtension)
            XCTAssertEqual(Fixtures.typeIdentifier(of: output), format.utType.identifier, "\(format)")
            XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 320, height: 200), "\(format)")
        }
    }

    func testCompressShrinksAndStripsMetadata() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 3000, height: 2000),
                                        to: folder.appendingPathComponent("holiday.jpg"), type: .jpeg, quality: 1.0, exif: true)
        let options = ImageOptions(quality: 0.5, maxPixelSize: 1500, onlyKeepIfSmaller: true, outputSuffix: "compressed")
        let result = try ImageProcessor.process(input, options: options)
        let output = try XCTUnwrap(result.output)
        XCTAssertEqual(output.lastPathComponent, "holiday-compressed.jpg")
        XCTAssertLessThan(result.outputBytes, result.inputBytes / 2)
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 1500, height: 1000))
        let props = Fixtures.properties(of: output)
        XCTAssertNil(props[kCGImagePropertyGPSDictionary], "Location must be removed by default")
    }

    func testPreserveMetadataKeepsGPS() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 600, height: 400),
                                        to: folder.appendingPathComponent("trip.jpg"), type: .jpeg, exif: true)
        let result = try ImageProcessor.process(input, options: ImageOptions(quality: 0.7, preserveMetadata: true))
        let props = Fixtures.properties(of: try XCTUnwrap(result.output))
        XCTAssertNotNil(props[kCGImagePropertyGPSDictionary])
    }

    func testOnlyKeepIfSmallerKeepsOriginal() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 300, height: 300),
                                        to: folder.appendingPathComponent("tiny.jpg"), type: .jpeg, quality: 0.2)
        let result = try ImageProcessor.process(input, options: ImageOptions(quality: 1.0, onlyKeepIfSmaller: true, outputSuffix: "c"))
        XCTAssertNil(result.output)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(files, ["tiny.jpg"], "No extra file should be left behind")
    }

    func testEXIFOrientationIsApplied() throws {
        // Stored 400×200 landscape, but orientation 6 means "rotate 90° clockwise to display".
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 400, height: 200),
                                        to: folder.appendingPathComponent("phone.jpg"), type: .jpeg, orientation: 6)
        XCTAssertEqual(ImageProcessor.uprightPixelSize(of: input), CGSize(width: 200, height: 400))
        let result = try ImageProcessor.process(input, options: ImageOptions(format: .png))
        let output = try XCTUnwrap(result.output)
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 200, height: 400))
        let orientation = (Fixtures.properties(of: output)[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        XCTAssertEqual(orientation, 1)
        // Red marker was top-left; after a clockwise turn it is top-right.
        let image = try XCTUnwrap(Fixtures.loadImage(output))
        let topRight = Fixtures.pixel(image, x: 190, y: 10)
        XCTAssertGreaterThan(topRight.r, 200)
        XCTAssertLessThan(topRight.g, 60)
    }

    func testResizeByScaleNeverUpscales() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 1000, height: 500),
                                        to: folder.appendingPathComponent("wide.png"), type: .png)
        let half = try ImageProcessor.process(input, options: ImageOptions(scale: 0.5, outputSuffix: "half"))
        XCTAssertEqual(Fixtures.pixelSize(of: try XCTUnwrap(half.output)), CGSize(width: 500, height: 250))
        let big = try ImageProcessor.process(input, options: ImageOptions(maxPixelSize: 5000, outputSuffix: "big"))
        XCTAssertEqual(Fixtures.pixelSize(of: try XCTUnwrap(big.output)), CGSize(width: 1000, height: 500))
    }

    func testCropGeometry() {
        let size = CGSize(width: 4000, height: 3000)
        XCTAssertEqual(ImageProcessor.cropRect(for: .aspectRatio(width: 1, height: 1), imageSize: size),
                       CGRect(x: 500, y: 0, width: 3000, height: 3000))
        XCTAssertEqual(ImageProcessor.cropRect(for: .aspectRatio(width: 16, height: 9), imageSize: size),
                       CGRect(x: 0, y: 375, width: 4000, height: 2250))
        XCTAssertEqual(ImageProcessor.cropRect(for: .normalizedRect(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.5)), imageSize: size),
                       CGRect(x: 1000, y: 1500, width: 2000, height: 1500))
        XCTAssertNil(ImageProcessor.cropRect(for: .none, imageSize: size))
        XCTAssertNil(ImageProcessor.cropRect(for: .normalizedRect(CGRect(x: 2, y: 2, width: 1, height: 1)), imageSize: size))
    }

    func testCropTopLeftQuarterKeepsRedMarker() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 800, height: 800),
                                        to: folder.appendingPathComponent("square.png"), type: .png)
        let crop = CropMode.normalizedRect(CGRect(x: 0, y: 0, width: 0.25, height: 0.25))
        let result = try ImageProcessor.process(input, options: ImageOptions(crop: crop, outputSuffix: "cropped"))
        let output = try XCTUnwrap(result.output)
        XCTAssertEqual(Fixtures.pixelSize(of: output), CGSize(width: 200, height: 200))
        let image = try XCTUnwrap(Fixtures.loadImage(output))
        let center = Fixtures.pixel(image, x: 100, y: 100)
        XCTAssertGreaterThan(center.r, 200)
        XCTAssertLessThan(center.g, 60)
    }

    func testCropThenResize() throws {
        let input = Fixtures.writeImage(Fixtures.makeImage(width: 4000, height: 3000),
                                        to: folder.appendingPathComponent("big.jpg"), type: .jpeg)
        let options = ImageOptions(maxPixelSize: 1080, crop: .aspectRatio(width: 1, height: 1), outputSuffix: "square")
        let result = try ImageProcessor.process(input, options: options)
        XCTAssertEqual(Fixtures.pixelSize(of: try XCTUnwrap(result.output)), CGSize(width: 1080, height: 1080))
    }

    func testUnreadableFileThrows() throws {
        let bogus = folder.appendingPathComponent("notes.jpg")
        try Data("hello".utf8).write(to: bogus)
        XCTAssertThrowsError(try ImageProcessor.process(bogus, options: ImageOptions()))
    }
}
