import XCTest
@testable import OneToolKit

final class CoreTests: XCTestCase {
    func testPageRangesParsing() throws {
        XCTAssertEqual(try PageRanges.parse("1-3, 5, 8-", pageCount: 10), [1...3, 5...5, 8...10])
        XCTAssertEqual(try PageRanges.parse("-2", pageCount: 10), [1...2])
        XCTAssertEqual(try PageRanges.parse(" 4 – 6 ; 9 ", pageCount: 10), [4...6, 9...9])
        XCTAssertThrowsError(try PageRanges.parse("", pageCount: 10))
        XCTAssertThrowsError(try PageRanges.parse("0", pageCount: 10))
        XCTAssertThrowsError(try PageRanges.parse("5-3", pageCount: 10))
        XCTAssertThrowsError(try PageRanges.parse("11", pageCount: 10))
        XCTAssertThrowsError(try PageRanges.parse("abc", pageCount: 10))
        XCTAssertThrowsError(try PageRanges.parse("1-2-3", pageCount: 10))
    }

    func testOutputNamingNeverOverwrites() throws {
        let folder = try Fixtures.makeTempFolder()
        let input = folder.appendingPathComponent("photo.png")
        let first = OutputNaming.outputURL(for: input, suffix: "compressed", pathExtension: "jpg")
        XCTAssertEqual(first.lastPathComponent, "photo-compressed.jpg")
        FileManager.default.createFile(atPath: first.path, contents: Data([1]))
        let second = OutputNaming.outputURL(for: input, suffix: "compressed", pathExtension: "jpg")
        XCTAssertEqual(second.lastPathComponent, "photo-compressed 2.jpg")
        let made = try OutputNaming.makeUniqueFolder(in: folder, named: "Out")
        let madeAgain = try OutputNaming.makeUniqueFolder(in: folder, named: "Out")
        XCTAssertEqual(made.lastPathComponent, "Out")
        XCTAssertEqual(madeAgain.lastPathComponent, "Out 2")
    }

    func testSizeComparisonText() {
        XCTAssertTrue(FileInfo.comparison(from: 1000, to: 250).hasSuffix("(−75%)"))
        XCTAssertTrue(FileInfo.comparison(from: 1000, to: 1500).hasSuffix("(+50%)"))
    }

    func testProcessRunnerReportsFailure() async {
        do {
            try await ProcessRunner.run("/usr/bin/false", [])
            XCTFail("Expected failure")
        } catch {
            XCTAssertNotNil(error as? ToolError)
        }
    }
}
