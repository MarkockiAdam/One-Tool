import CryptoKit
import Foundation

public enum ChecksumAlgorithm: String, CaseIterable, Identifiable, Sendable {
    case sha256, sha1, md5
    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .sha256: return "SHA-256"
        case .sha1: return "SHA-1"
        case .md5: return "MD5"
        }
    }
}

/// File fingerprints, to check a download or a copy is exactly the original.
public enum Checksum {
    public static func compute(_ url: URL, algorithm: ChecksumAlgorithm = .sha256,
                               progress: ((Double) -> Void)? = nil) throws -> String {
        switch algorithm {
        case .sha256: return try digest(SHA256.self, of: url, progress: progress)
        case .sha1: return try digest(Insecure.SHA1.self, of: url, progress: progress)
        case .md5: return try digest(Insecure.MD5.self, of: url, progress: progress)
        }
    }

    public static func compute(_ data: Data, algorithm: ChecksumAlgorithm = .sha256) -> String {
        switch algorithm {
        case .sha256: return hex(SHA256.hash(data: data))
        case .sha1: return hex(Insecure.SHA1.hash(data: data))
        case .md5: return hex(Insecure.MD5.hash(data: data))
        }
    }

    /// True when `expected` (as pasted, any case, spaces ignored) equals `actual`.
    public static func matches(_ expected: String, _ actual: String) -> Bool {
        let cleaned = expected.lowercased().filter { !$0.isWhitespace }
        return !cleaned.isEmpty && cleaned == actual.lowercased()
    }

    static func digest<H: HashFunction>(_ type: H.Type, of url: URL, progress: ((Double) -> Void)?) throws -> String {
        if FileInfo.isDirectory(url) {
            throw ToolError.invalidInput("“\(url.lastPathComponent)” is a folder or app. Zip it first, then check the .zip file.")
        }
        guard let handle = try? FileHandle(forReadingFrom: url) else { throw ToolError.unreadable(url.lastPathComponent) }
        defer { try? handle.close() }
        let total = max(FileInfo.size(of: url), 1)
        var hasher = H()
        var done: Int64 = 0
        while true {
            if Task.isCancelled { throw ToolError.cancelled }
            let chunk = try autoreleasepool { try handle.read(upToCount: 4 * 1024 * 1024) } ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
            done += Int64(chunk.count)
            progress?(Double(done) / Double(total))
        }
        return hex(hasher.finalize())
    }

    static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
