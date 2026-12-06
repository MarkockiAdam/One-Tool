import Foundation

/// Builds output file names that never overwrite anything.
/// `photo.png` + suffix "compressed" + ext "jpg" → `photo-compressed.jpg`, then `photo-compressed 2.jpg`, …
public enum OutputNaming {
    public static func outputURL(
        for input: URL,
        suffix: String? = nil,
        pathExtension: String? = nil,
        in folder: URL? = nil
    ) -> URL {
        let directory = folder ?? input.deletingLastPathComponent()
        var base = input.deletingPathExtension().lastPathComponent
        if let suffix, !suffix.isEmpty { base += "-\(suffix)" }
        return uniqueURL(in: directory, baseName: base, pathExtension: pathExtension ?? input.pathExtension)
    }

    public static func uniqueURL(in folder: URL, baseName: String, pathExtension ext: String, isDirectory: Bool = false) -> URL {
        func make(_ name: String) -> URL {
            folder.appendingPathComponent(ext.isEmpty ? name : "\(name).\(ext)", isDirectory: isDirectory)
        }
        var candidate = make(baseName)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = make("\(baseName) \(counter)")
            counter += 1
        }
        return candidate
    }

    /// Creates a new, uniquely named folder and returns it.
    public static func makeUniqueFolder(in parent: URL, named name: String) throws -> URL {
        let url = uniqueURL(in: parent, baseName: name, pathExtension: "", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
