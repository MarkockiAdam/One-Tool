import Foundation

/// Runs a built-in macOS command-line tool (ditto, tar, …) off the main thread.
public enum ProcessRunner {
    public static func run(_ executable: String, _ arguments: [String], currentDirectory: URL? = nil) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try runSync(executable, arguments, currentDirectory: currentDirectory)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public static func runSync(_ executable: String, _ arguments: [String], currentDirectory: URL? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let currentDirectory { process.currentDirectoryURL = currentDirectory }
        // stdout is discarded so a chatty tool can never fill the pipe and deadlock us.
        process.standardOutput = FileHandle.nullDevice
        let errorPipe = Pipe()
        process.standardError = errorPipe
        let name = URL(fileURLWithPath: executable).lastPathComponent
        do {
            try process.run()
        } catch {
            throw ToolError.externalToolFailed(tool: name, message: error.localizedDescription)
        }
        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw ToolError.externalToolFailed(tool: name, message: message)
        }
    }
}
