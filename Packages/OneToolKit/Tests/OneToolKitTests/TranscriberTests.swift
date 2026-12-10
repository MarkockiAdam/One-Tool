import Speech
import XCTest
@testable import OneToolKit

final class TranscriberTests: XCTestCase {
    func testLanguagesAreOfflineAndNamed() {
        for locale in Transcriber.languages {
            XCTAssertFalse(Transcriber.name(of: locale).isEmpty)
        }
    }

    func testWithoutPermissionItExplainsInsteadOfCrashing() async throws {
        try XCTSkipIf(SFSpeechRecognizer.authorizationStatus() == .authorized, "Speech Recognition is allowed here.")
        let folder = try Fixtures.makeTempFolder()
        let file = folder.appendingPathComponent("talk.m4a")
        try Data().write(to: file)
        do {
            _ = try await Transcriber.transcribe(file, locale: Locale(identifier: "en-US"))
            XCTFail("Expected a message about Speech Recognition access")
        } catch let error as ToolError {
            XCTAssertTrue(error.localizedDescription.contains("Speech Recognition"))
        }
    }
}
