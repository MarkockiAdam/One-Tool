import AVFoundation
import XCTest
@testable import OneToolKit

final class VideoDownloaderTests: XCTestCase {
    func testKnowsALink() {
        XCTAssertTrue(VideoDownloader.isLink("https://www.youtube.com/watch?v=jNQXAC9IVRw"))
        XCTAssertTrue(VideoDownloader.isLink("  https://youtu.be/jNQXAC9IVRw \n"))
        XCTAssertFalse(VideoDownloader.isLink("youtube video"))
        XCTAssertFalse(VideoDownloader.isLink("file:///etc/passwd"))
        XCTAssertFalse(VideoDownloader.isLink("-o /tmp/x"))
    }

    func testReadsProgressLines() {
        XCTAssertEqual(VideoDownloader.parseProgress("OT 137  42.5%"), .init(format: "137", fraction: 0.425))
        XCTAssertEqual(VideoDownloader.parseProgress("OT 140-drc 100.0%"), .init(format: "140-drc", fraction: 1))
        XCTAssertNil(VideoDownloader.parseProgress("[youtube] Extracting URL"))
    }

    func testTitlesLoseTheFormatMark() {
        XCTAssertEqual(VideoDownloader.title(of: URL(fileURLWithPath: "/t/Me at the zoo.f133.mp4")), "Me at the zoo")
        XCTAssertEqual(VideoDownloader.title(of: URL(fileURLWithPath: "/t/Talk.f140-drc.m4a")), "Talk")
        XCTAssertEqual(VideoDownloader.title(of: URL(fileURLWithPath: "/t/Version 2.final.mp4")), "Version 2.final")
        XCTAssertEqual(VideoDownloader.title(of: URL(fileURLWithPath: "/t/Song.mp4")), "Song")
    }

    func testErrorsInPlainWords() {
        XCTAssertTrue(VideoDownloader.friendlyError("ERROR: [youtube] abc: Private video. Sign in").contains("private"))
        XCTAssertTrue(VideoDownloader.friendlyError("ERROR: Unsupported URL: https://x.com").contains("can’t download"))
        XCTAssertTrue(VideoDownloader.friendlyError("ERROR: something odd").contains("something odd"))
    }

    func testRefusesNonLinksAndAMissingHelper() async throws {
        let folder = try Fixtures.makeTempFolder()
        let downloader = VideoDownloader(helper: folder.appendingPathComponent("missing"))
        do {
            _ = try await downloader.download("not a link", choice: .audio, to: folder)
            XCTFail("expected an error")
        } catch let error as ToolError {
            XCTAssertTrue(error.localizedDescription.contains("https://"))
        }
        do {
            _ = try await downloader.download("https://www.youtube.com/watch?v=x", choice: .audio, to: folder)
            XCTFail("expected an error")
        } catch let error as ToolError {
            XCTAssertTrue(error.localizedDescription.contains("helper"))
        }
    }

    func testJoinsPictureAndSound() async throws {
        let folder = try Fixtures.makeTempFolder()
        let silent = await Fixtures.writeVideo(to: folder.appendingPathComponent("picture.mp4"), seconds: 2)
        let picture = try XCTUnwrap(silent)
        let sound = folder.appendingPathComponent("sound.m4a")
        try ProcessRunner.runSync("/usr/bin/say", ["-o", sound.path, "--file-format=m4af", "--data-format=aac", "Hello"])
        let output = folder.appendingPathComponent("joined.mp4")
        try await VideoDownloader.join(video: picture, audio: sound, to: output)
        let asset = AVURLAsset(url: output)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(videoTracks.count, 1)
        XCTAssertEqual(audioTracks.count, 1)
    }
}
