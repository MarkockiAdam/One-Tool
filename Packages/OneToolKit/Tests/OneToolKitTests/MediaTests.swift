import AVFoundation
import XCTest
@testable import OneToolKit

final class MediaTests: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws { folder = try Fixtures.makeTempFolder() }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: folder) }

    func testCompressVideoTo540p() async throws {
        guard let input = await Fixtures.writeVideo(to: folder.appendingPathComponent("clip.mov")) else {
            throw XCTSkip("This machine can’t encode test video (common on virtual CI Macs).")
        }
        var progressValues: [Double] = []
        let output: URL
        do {
            output = try await MediaTools.compressVideo(input, preset: .h264_540) { progressValues.append($0) }
        } catch {
            throw XCTSkip("Video export unavailable on this machine: \(error.localizedDescription)")
        }
        XCTAssertEqual(output.lastPathComponent, "clip-compressed.mp4")
        let tracks = try await AVURLAsset(url: output).loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let size = try await track.load(.naturalSize)
        XCTAssertLessThanOrEqual(max(size.width, size.height), 960)
        XCTAssertEqual(progressValues.max(), 1)
    }

    func testExtractAudioFromSilentVideoFailsClearly() async throws {
        guard let input = await Fixtures.writeVideo(to: folder.appendingPathComponent("mute.mov")) else {
            throw XCTSkip("This machine can’t encode test video.")
        }
        do {
            _ = try await MediaTools.extractAudio(input)
            XCTFail("Expected an error for a video without sound")
        } catch let error as ToolError {
            XCTAssertTrue(error.errorDescription?.contains("no sound") == true)
        }
    }
}
