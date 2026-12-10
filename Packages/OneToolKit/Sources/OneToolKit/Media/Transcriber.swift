import Foundation
import Speech
import UniformTypeIdentifiers

public struct TranscriptResult: Sendable {
    public let output: URL
    public let text: String
}

/// Turns speech in audio or video into text, on this Mac. Nothing is sent to Apple or anyone else.
public enum Transcriber {
    /// Languages this Mac can transcribe without the internet.
    public static var languages: [Locale] {
        SFSpeechRecognizer.supportedLocales()
            .filter { SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true }
            .sorted { name(of: $0) < name(of: $1) }
    }

    public static func name(of locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    /// Asks macOS once for permission to recognise speech. True when allowed.
    public static func requestAccess() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .authorized { return true }
        return await withCheckedContinuation { done in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
    }

    /// Saves the words spoken in `input` as a .txt file next to it, and returns them.
    public static func transcribe(_ input: URL, locale: Locale, outputFolder: URL? = nil) async throws -> TranscriptResult {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw ToolError.unsupported("One Tool needs Speech Recognition access. Turn it on in System Settings › Privacy & Security › Speech Recognition.")
        }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition else {
            throw ToolError.unsupported("This Mac can’t turn \(name(of: locale)) speech into text without the internet. Pick another language.")
        }

        // Speech reads audio files. For a video, take its sound out first, into a temporary folder.
        var audio = input
        var temporary: URL?
        if UTType(filenameExtension: input.pathExtension)?.conforms(to: .movie) == true {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            temporary = folder
            audio = try await MediaTools.extractAudio(input, outputFolder: folder)
        }
        defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }

        let request = SFSpeechURLRecognitionRequest(url: audio)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        let text = try await recognize(request, with: recognizer, name: input.lastPathComponent)

        let output = OutputNaming.outputURL(for: input, suffix: "transcript", pathExtension: "txt", in: outputFolder)
        do {
            try text.write(to: output, atomically: true, encoding: .utf8)
        } catch {
            throw ToolError.writeFailed(output.lastPathComponent)
        }
        return TranscriptResult(output: output, text: text)
    }

    private static func recognize(_ request: SFSpeechURLRecognitionRequest, with recognizer: SFSpeechRecognizer,
                                  name: String) async throws -> String {
        /// Hands back the answer once, and lets Stop cancel the recognition.
        final class Run: @unchecked Sendable {
            private let lock = NSLock()
            private var done = false
            var task: SFSpeechRecognitionTask?
            func claim() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
        }
        let run = Run()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
                run.task = recognizer.recognitionTask(with: request) { result, error in
                    if let result, result.isFinal {
                        let text = result.bestTranscription.formattedString
                        guard run.claim() else { return }
                        if text.isEmpty {
                            continuation.resume(throwing: ToolError.invalidInput("No speech found in “\(name)”."))
                        } else {
                            continuation.resume(returning: text)
                        }
                    } else if error != nil, run.claim() {
                        continuation.resume(throwing: ToolError.invalidInput("No speech found in “\(name)”, or it couldn’t be read."))
                    }
                }
            }
        } onCancel: {
            run.task?.cancel()
        }
    }
}
