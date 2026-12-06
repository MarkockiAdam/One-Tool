import Foundation

public enum FileInfo {
    /// Size in bytes of a file, or the total of all files inside a folder.
    public static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isDirectory == true {
            var total: Int64 = 0
            let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys))
            while let item = enumerator?.nextObject() as? URL {
                total += Int64((try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
            return total
        }
        return Int64(values.fileSize ?? 0)
    }

    public static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// "2.4 MB → 640 KB (−73%)"
    public static func comparison(from before: Int64, to after: Int64) -> String {
        guard before > 0 else { return formatted(after) }
        let change = Double(after - before) / Double(before) * 100
        let sign = change <= 0 ? "−" : "+"
        return "\(formatted(before)) → \(formatted(after)) (\(sign)\(Int(abs(change).rounded()))%)"
    }

    public static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }
}
