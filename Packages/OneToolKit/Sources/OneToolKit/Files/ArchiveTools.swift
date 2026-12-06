import Foundation

public enum ArchiveTools {
    /// Archive types One Tool can open, using tools built into macOS (ditto and bsdtar/libarchive).
    public static let extractableExtensions: Set<String> = [
        "zip", "tar", "tgz", "gz", "tbz", "tbz2", "bz2", "txz", "xz", "7z", "rar", "cpio", "xar",
    ]

    public static func canExtract(_ url: URL) -> Bool {
        extractableExtensions.contains(url.pathExtension.lowercased())
    }

    /// Default name: "Report.zip" for one item, "Archive.zip" for several.
    public static func defaultZipURL(for items: [URL], in folder: URL? = nil) -> URL {
        let directory = folder ?? items.first?.deletingLastPathComponent() ?? FileManager.default.temporaryDirectory
        let base = items.count == 1 ? items[0].deletingPathExtension().lastPathComponent : "Archive"
        return OutputNaming.uniqueURL(in: directory, baseName: base, pathExtension: "zip")
    }

    /// Creates a Finder-compatible .zip of files and/or folders.
    public static func zip(_ items: [URL], to output: URL) async throws {
        guard !items.isEmpty else { throw ToolError.invalidInput("Add at least one file or folder.") }
        if items.count == 1 {
            try await ProcessRunner.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", items[0].path, output.path])
            return
        }
        // Several items: gather them in a staging folder (APFS clones make this nearly free), then zip its contents.
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("OneTool-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        for item in items {
            let ext = FileInfo.isDirectory(item) ? "" : item.pathExtension
            let base = ext.isEmpty ? item.lastPathComponent : item.deletingPathExtension().lastPathComponent
            let destination = OutputNaming.uniqueURL(in: staging, baseName: base, pathExtension: ext)
            try FileManager.default.copyItem(at: item, to: destination)
        }
        try await ProcessRunner.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", staging.path, output.path])
    }

    /// Extracts next to the archive (or into `outputFolder`). Like Archive Utility, a single top-level
    /// item is placed directly instead of being wrapped in an extra folder. Returns what was created.
    public static func extract(_ archive: URL, outputFolder: URL? = nil) async throws -> URL {
        guard canExtract(archive) else {
            throw ToolError.unsupported("“\(archive.lastPathComponent)” isn’t an archive type One Tool can open.")
        }
        let parent = outputFolder ?? archive.deletingLastPathComponent()
        let staging = parent.appendingPathComponent(".OneTool-extract-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }

        if archive.pathExtension.lowercased() == "zip" {
            try await ProcessRunner.run("/usr/bin/ditto", ["-x", "-k", archive.path, staging.path])
        } else {
            try await ProcessRunner.run("/usr/bin/tar", ["-xf", archive.path, "-C", staging.path])
        }

        let contents = try FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent != "__MACOSX" && $0.lastPathComponent != ".DS_Store" }
        guard !contents.isEmpty else { throw ToolError.invalidInput("“\(archive.lastPathComponent)” is empty.") }

        if contents.count == 1 {
            let item = contents[0]
            let isDirectory = FileInfo.isDirectory(item)
            let ext = isDirectory ? "" : item.pathExtension
            let base = ext.isEmpty ? item.lastPathComponent : item.deletingPathExtension().lastPathComponent
            let destination = OutputNaming.uniqueURL(in: parent, baseName: base, pathExtension: ext, isDirectory: isDirectory)
            try FileManager.default.moveItem(at: item, to: destination)
            return destination
        }

        let folder = OutputNaming.uniqueURL(in: parent, baseName: archiveBaseName(archive), pathExtension: "", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in contents {
            try FileManager.default.moveItem(at: item, to: folder.appendingPathComponent(item.lastPathComponent))
        }
        return folder
    }

    /// "photos.tar.gz" → "photos"
    public static func archiveBaseName(_ url: URL) -> String {
        var name = url.deletingPathExtension()
        if name.pathExtension.lowercased() == "tar" { name = name.deletingPathExtension() }
        return name.lastPathComponent
    }
}
