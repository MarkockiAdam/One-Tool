import Foundation

/// Errors every tool can surface to the user. Messages are written for people, not developers.
public enum ToolError: LocalizedError, Equatable {
    case unreadable(String)
    case unsupported(String)
    case writeFailed(String)
    case invalidInput(String)
    case externalToolFailed(tool: String, message: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .unreadable(let name):
            return "Couldn’t open “\(name)”. The file may be damaged or in a format One Tool can’t read."
        case .unsupported(let what):
            return what
        case .writeFailed(let name):
            return "Couldn’t save “\(name)”. Check that the folder is writable and there is free disk space."
        case .invalidInput(let message):
            return message
        case .externalToolFailed(let tool, let message):
            return message.isEmpty ? "\(tool) failed." : "\(tool) failed: \(message)"
        case .cancelled:
            return "Cancelled."
        }
    }
}
