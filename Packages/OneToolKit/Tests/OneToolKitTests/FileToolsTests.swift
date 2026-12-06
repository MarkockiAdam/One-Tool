import XCTest
@testable import OneToolKit

final class FileToolsTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    private func randomData(_ count: Int) -> Data {
        Data((0..<count).map { _ in UInt8.random(in: 0...255) })
    }

    func testZipSingleFolderAndExtractRoundTrip() async throws {
        let project = folder.appendingPathComponent("Project", isDirectory: true)
        try FileManager.default.createDirectory(at: project.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: project.appendingPathComponent("a.txt"))
        try randomData(10_000).write(to: project.appendingPathComponent("sub/b.bin"))

        let zip = ArchiveTools.defaultZipURL(for: [project])
        XCTAssertEqual(zip.lastPathComponent, "Project.zip")
        try await ArchiveTools.zip([project], to: zip)
        XCTAssertGreaterThan(FileInfo.size(of: zip), 0)

        let out = folder.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let extracted = try await ArchiveTools.extract(zip, outputFolder: out)
        XCTAssertEqual(extracted.lastPathComponent, "Project", "Single top-level folder is not double-wrapped")
        XCTAssertEqual(try String(contentsOf: extracted.appendingPathComponent("a.txt")), "hello")
        XCTAssertEqual(FileInfo.size(of: extracted.appendingPathComponent("sub/b.bin")), 10_000)
    }

    func testZipSeveralItemsFromDifferentFolders() async throws {
        let one = folder.appendingPathComponent("x/report.txt")
        let two = folder.appendingPathComponent("y/report.txt")
        for url in [one, two] {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(url.path.utf8).write(to: url)
        }
        let zip = ArchiveTools.defaultZipURL(for: [one, two], in: folder)
        XCTAssertEqual(zip.lastPathComponent, "Archive.zip")
        try await ArchiveTools.zip([one, two], to: zip)
        let extracted = try await ArchiveTools.extract(zip)
        let names = try FileManager.default.contentsOfDirectory(atPath: extracted.path).sorted()
        XCTAssertEqual(names, ["report 2.txt", "report.txt"], "Same names are kept apart, nothing overwritten")
    }

    func testExtractTarGz() async throws {
        let source = folder.appendingPathComponent("src", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("one".utf8).write(to: source.appendingPathComponent("1.txt"))
        try Data("two".utf8).write(to: source.appendingPathComponent("2.txt"))
        let archive = folder.appendingPathComponent("bundle.tar.gz")
        try ProcessRunner.runSync("/usr/bin/tar", ["-czf", archive.path, "-C", source.path, "1.txt", "2.txt"])
        XCTAssertEqual(ArchiveTools.archiveBaseName(archive), "bundle")
        let extracted = try await ArchiveTools.extract(archive)
        XCTAssertEqual(extracted.lastPathComponent, "bundle")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: extracted.path).sorted(), ["1.txt", "2.txt"])
    }

    func testExtractRejectsUnknownTypes() async throws {
        let file = folder.appendingPathComponent("notes.txt")
        try Data("x".utf8).write(to: file)
        do {
            _ = try await ArchiveTools.extract(file)
            XCTFail("Expected an error")
        } catch {}
    }

    func testSplitAndJoinRoundTrip() throws {
        let original = randomData(1_000_000)
        let input = folder.appendingPathComponent("movie.mp4")
        try original.write(to: input)

        var lastProgress = 0.0
        let parts = try FileSplitter.split(input, partSize: 300_000) { lastProgress = $0 }
        XCTAssertEqual(parts.count, 4)
        XCTAssertEqual(parts.map(\.lastPathComponent), ["movie.mp4.001", "movie.mp4.002", "movie.mp4.003", "movie.mp4.004"])
        XCTAssertEqual(parts.map { FileInfo.size(of: $0) }, [300_000, 300_000, 300_000, 100_000])
        XCTAssertEqual(lastProgress, 1, accuracy: 0.0001)

        try FileManager.default.removeItem(at: input)
        let joined = try FileSplitter.join(parts[2]) // any part works
        XCTAssertEqual(joined.lastPathComponent, "movie.mp4")
        XCTAssertEqual(joined.deletingLastPathComponent().standardizedFileURL, folder.standardizedFileURL)
        XCTAssertEqual(try Data(contentsOf: joined), original)
    }

    func testSplitIntoPartsCount() throws {
        let input = folder.appendingPathComponent("data.bin")
        try randomData(100_001).write(to: input)
        let parts = try FileSplitter.split(input, parts: 3)
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts.reduce(Int64(0)) { $0 + FileInfo.size(of: $1) }, 100_001)
    }

    func testJoinDetectsMissingPart() throws {
        let input = folder.appendingPathComponent("doc.pdf")
        try randomData(50_000).write(to: input)
        let parts = try FileSplitter.split(input, partSize: 10_000)
        try FileManager.default.removeItem(at: parts[2])
        XCTAssertThrowsError(try FileSplitter.join(parts[0]))
    }

    func testSplitRejectsSmallFiles() throws {
        let input = folder.appendingPathComponent("small.txt")
        try Data("hi".utf8).write(to: input)
        XCTAssertThrowsError(try FileSplitter.split(input, partSize: 1_000))
    }
}
