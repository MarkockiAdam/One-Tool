import Foundation

/// Splits big files into numbered parts (name.ext.001, .002, …) and joins them back.
/// The naming is compatible with 7-Zip, HJSplit and `cat`.
public enum FileSplitter {
    static let bufferSize = 4 * 1024 * 1024

    public static func split(
        _ input: URL,
        partSize: Int64,
        outputFolder: URL? = nil,
        progress: ((Double) -> Void)? = nil
    ) throws -> [URL] {
        guard partSize > 0 else { throw ToolError.invalidInput("The part size must be bigger than zero.") }
        let total = FileInfo.size(of: input)
        guard total > 0 else { throw ToolError.invalidInput("“\(input.lastPathComponent)” is empty.") }
        guard total > partSize else {
            throw ToolError.invalidInput("“\(input.lastPathComponent)” is already smaller than \(FileInfo.formatted(partSize)).")
        }
        let partCount = Int((total + partSize - 1) / partSize)
        guard partCount <= 999 else {
            throw ToolError.invalidInput("That would make \(partCount) parts. Choose a bigger part size (999 parts at most).")
        }

        guard let reader = try? FileHandle(forReadingFrom: input) else { throw ToolError.unreadable(input.lastPathComponent) }
        defer { try? reader.close() }

        let parent = outputFolder ?? input.deletingLastPathComponent()
        let folder = try OutputNaming.makeUniqueFolder(in: parent, named: "\(input.lastPathComponent) (parts)")
        var outputs: [URL] = []
        var written: Int64 = 0

        for index in 1...partCount {
            let url = folder.appendingPathComponent(input.lastPathComponent + "." + String(format: "%03d", index))
            guard FileManager.default.createFile(atPath: url.path, contents: nil),
                  let writer = try? FileHandle(forWritingTo: url) else { throw ToolError.writeFailed(url.lastPathComponent) }
            defer { try? writer.close() }
            var remaining = partSize
            while remaining > 0 {
                let chunk = try reader.read(upToCount: Int(min(Int64(bufferSize), remaining))) ?? Data()
                if chunk.isEmpty { break }
                try writer.write(contentsOf: chunk)
                remaining -= Int64(chunk.count)
                written += Int64(chunk.count)
                progress?(Double(written) / Double(total))
            }
            outputs.append(url)
        }
        return outputs
    }

    public static func split(_ input: URL, parts: Int, outputFolder: URL? = nil, progress: ((Double) -> Void)? = nil) throws -> [URL] {
        guard parts >= 2 else { throw ToolError.invalidInput("Choose at least 2 parts.") }
        let total = FileInfo.size(of: input)
        let size = max(1, (total + Int64(parts) - 1) / Int64(parts))
        return try split(input, partSize: size, outputFolder: outputFolder, progress: progress)
    }

    /// True for names like "movie.mp4.001".
    public static func isPart(_ url: URL) -> Bool {
        let ext = url.pathExtension
        return ext.count >= 3 && ext.allSatisfy(\.isNumber) && !url.deletingPathExtension().lastPathComponent.isEmpty
    }

    /// All parts belonging to the same set as `part`, in order.
    public static func parts(matching part: URL) throws -> [URL] {
        guard isPart(part) else {
            throw ToolError.invalidInput("“\(part.lastPathComponent)” isn’t a split part. Parts end in .001, .002, …")
        }
        let base = part.deletingPathExtension().lastPathComponent
        let folder = part.deletingLastPathComponent()
        let siblings = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { isPart($0) && $0.deletingPathExtension().lastPathComponent == base }
            .sorted { (Int($0.pathExtension) ?? 0) < (Int($1.pathExtension) ?? 0) }
        let numbers = siblings.compactMap { Int($0.pathExtension) }
        guard let first = numbers.first, numbers == Array(first..<(first + numbers.count)) else {
            throw ToolError.invalidInput("Some parts of “\(base)” are missing.")
        }
        return siblings
    }

    /// Joins every part in the set. Returns the rebuilt file, saved next to the parts' folder.
    public static func join(_ anyPart: URL, outputFolder: URL? = nil, progress: ((Double) -> Void)? = nil) throws -> URL {
        let parts = try parts(matching: anyPart)
        let originalName = anyPart.deletingPathExtension().lastPathComponent
        let partsFolder = anyPart.deletingLastPathComponent()
        let destinationFolder = outputFolder
            ?? (partsFolder.lastPathComponent.hasSuffix("(parts)") ? partsFolder.deletingLastPathComponent() : partsFolder)
        let original = URL(fileURLWithPath: originalName)
        let output = OutputNaming.uniqueURL(in: destinationFolder, baseName: original.deletingPathExtension().lastPathComponent,
                                            pathExtension: original.pathExtension)

        let total = parts.reduce(Int64(0)) { $0 + FileInfo.size(of: $1) }
        guard FileManager.default.createFile(atPath: output.path, contents: nil),
              let writer = try? FileHandle(forWritingTo: output) else { throw ToolError.writeFailed(output.lastPathComponent) }
        defer { try? writer.close() }
        var written: Int64 = 0
        for part in parts {
            guard let reader = try? FileHandle(forReadingFrom: part) else { throw ToolError.unreadable(part.lastPathComponent) }
            defer { try? reader.close() }
            while let chunk = try reader.read(upToCount: bufferSize), !chunk.isEmpty {
                try writer.write(contentsOf: chunk)
                written += Int64(chunk.count)
                progress?(total > 0 ? Double(written) / Double(total) : 1)
            }
        }
        return output
    }
}
