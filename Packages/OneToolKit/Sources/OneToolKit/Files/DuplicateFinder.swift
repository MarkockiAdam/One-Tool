import CryptoKit
import Foundation

/// Files with exactly the same contents, oldest first.
public struct DuplicateGroup: Identifiable, Equatable, Sendable {
    public let files: [URL]
    /// Size of one of them.
    public let bytes: Int64
    public var id: URL { files[0] }

    public init(files: [URL], bytes: Int64) {
        self.files = files
        self.bytes = bytes
    }
}

/// Finds files that are exactly the same inside, even when their names are different.
public enum DuplicateFinder {
    /// Looks through files and folders. Biggest savings come first.
    public static func find(in roots: [URL], progress: ((Double) -> Void)? = nil) throws -> [DuplicateGroup] {
        var bySize: [Int64: [URL]] = [:]
        var seen = Set<String>()
        for file in files(in: roots) {
            if Task.isCancelled { throw ToolError.cancelled }
            guard let entry = entry(for: file), seen.insert(entry.identity).inserted else { continue }
            bySize[entry.size, default: []].append(file)
        }
        // Only files of the same size can be the same, and most differ in the first few bytes. So few are read in full.
        let candidates = bySize.filter { $0.value.count > 1 }
        let totalBytes = max(candidates.reduce(Int64(0)) { $0 + $1.key * Int64($1.value.count) }, 1)
        var doneBytes: Int64 = 0
        var groups: [DuplicateGroup] = []
        for (size, files) in candidates {
            let sameStart = try Dictionary(grouping: files) { url -> String in
                if Task.isCancelled { throw ToolError.cancelled }
                return firstBytes(of: url) ?? UUID().uuidString // unreadable: never counts as the same
            }
            for group in sameStart.values where group.count > 1 {
                let same = try Dictionary(grouping: group) { url -> String in
                    do {
                        return try Checksum.compute(url)
                    } catch ToolError.cancelled {
                        throw ToolError.cancelled
                    } catch {
                        return UUID().uuidString
                    }
                }
                for match in same.values where match.count > 1 {
                    groups.append(DuplicateGroup(files: match.sorted(by: isOlder), bytes: size))
                }
            }
            doneBytes += size * Int64(files.count)
            progress?(Double(doneBytes) / Double(totalBytes))
        }
        return groups.sorted {
            let a = $0.bytes * Int64($0.files.count - 1), b = $1.bytes * Int64($1.files.count - 1)
            return a != b ? a > b : $0.files[0].path < $1.files[0].path
        }
    }

    /// Moves copies to the Bin. Each one is compared with the file you keep first, in case either changed since the search.
    /// Returns the copies that moved, and the ones left alone.
    public static func moveToBin(_ copies: [URL], keeping original: URL) -> (moved: [URL], skipped: [URL]) {
        var moved: [URL] = [], skipped: [URL] = []
        for copy in copies {
            let isOriginal = copy.resolvingSymlinksInPath().path == original.resolvingSymlinksInPath().path
            if !isOriginal, FileManager.default.contentsEqual(atPath: original.path, andPath: copy.path),
               (try? FileManager.default.trashItem(at: copy, resultingItemURL: nil)) != nil {
                moved.append(copy)
            } else {
                skipped.append(copy)
            }
        }
        return (moved, skipped)
    }

    // MARK: Looking through folders

    private static let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .ubiquitousItemDownloadingStatusKey]

    /// Hidden files are skipped, and so is the inside of apps and photo libraries: removing parts would break them.
    private static func files(in roots: [URL]) -> [URL] {
        roots.flatMap { root -> [URL] in
            guard FileInfo.isDirectory(root) else { return [root] }
            let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants])
            return (walker?.allObjects as? [URL]) ?? []
        }
    }

    private static func entry(for url: URL) -> (size: Int64, identity: String)? {
        guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
              let size = values.fileSize, size > 0 else { return nil }
        // Files that are only in iCloud would have to be downloaded to compare them.
        if let status = values.ubiquitousItemDownloadingStatus, status == .notDownloaded { return nil }
        // Two names for one file on disk (a hard link) are not two copies.
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return (Int64(size), "\(info.st_dev)-\(info.st_ino)")
    }

    private static func firstBytes(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 16 * 1024)).flatMap { $0 }.map { Checksum.compute($0) }
    }

    private static func isOlder(_ a: URL, _ b: URL) -> Bool {
        func date(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantFuture
        }
        let first = date(a), second = date(b)
        return first != second ? first < second : a.path.count < b.path.count
    }
}
