import Foundation

/// How to make the new names. The ending (.jpg, .pdf …) always stays the same.
public enum RenameRule: Equatable, Sendable {
    /// "Holiday 001", "Holiday 002" …
    case numbered(name: String, start: Int)
    /// Swaps words inside the name. Capital letters don't matter.
    case replace(find: String, with: String)
    case add(before: String, after: String)
    /// Puts the day the file was made in front: "2026-12-12 Report".
    case date
}

public struct RenameItem: Equatable, Sendable, Identifiable {
    public let from: URL
    public let to: URL
    public var id: URL { from }
    public var changes: Bool { from.lastPathComponent != to.lastPathComponent }

    public init(from: URL, to: URL) {
        self.from = from
        self.to = to
    }
}

/// Renames many files at once. It never writes over another file, and every rename can be undone.
public enum FileRenamer {
    /// The new names, in order. Nothing is renamed yet.
    public static func plan(_ files: [URL], rule: RenameRule) -> [RenameItem] {
        let batch = Set(files.map(key))
        var taken = Set<String>()
        let digits: Int = {
            guard case .numbered(_, let start) = rule else { return 0 }
            return max(2, String(start + files.count - 1).count)
        }()
        return files.enumerated().map { index, file in
            let ext = FileInfo.isDirectory(file) ? "" : file.pathExtension
            let old = ext.isEmpty ? file.lastPathComponent : file.deletingPathExtension().lastPathComponent
            let wanted: String
            switch rule {
            case .numbered(let name, let start):
                let number = String(format: "%0\(digits)d", start + index)
                wanted = clean(name).isEmpty ? number : "\(clean(name)) \(number)"
            case .replace(let find, let with):
                wanted = find.isEmpty ? old : old.replacingOccurrences(of: find, with: with, options: .caseInsensitive)
            case .add(let before, let after):
                wanted = before + old + after
            case .date:
                wanted = "\(day(of: file)) \(old)"
            }
            var base = wanted == old ? old : clean(wanted)
            if base.isEmpty { base = old } // a file can't have an empty name
            let folder = file.deletingLastPathComponent()
            func candidate(_ name: String) -> URL { folder.appendingPathComponent(ext.isEmpty ? name : "\(name).\(ext)") }
            var target = candidate(base)
            var counter = 2
            // Busy: another file in this batch gets that name, or a file outside the batch already has it.
            while taken.contains(key(target))
                    || (!batch.contains(key(target)) && FileManager.default.fileExists(atPath: target.path)) {
                target = candidate("\(base) \(counter)")
                counter += 1
            }
            taken.insert(key(target))
            return RenameItem(from: file, to: target)
        }
    }

    /// Renames the files and returns what changed. If one file can't be renamed, all of them get their old names back.
    @discardableResult
    public static func apply(_ items: [RenameItem]) throws -> [RenameItem] {
        let changes = items.filter(\.changes)
        let manager = FileManager.default
        // Two steps, so files can swap names (1 → 2 while 2 → 1).
        var parked: [(item: RenameItem, temporary: URL)] = []
        var done: [(item: RenameItem, temporary: URL)] = []
        func rollBack() {
            for entry in done.reversed() { try? manager.moveItem(at: entry.item.to, to: entry.temporary) }
            for entry in parked.reversed() { try? manager.moveItem(at: entry.temporary, to: entry.item.from) }
        }
        for item in changes {
            let temporary = item.from.deletingLastPathComponent().appendingPathComponent(".onetool-\(UUID().uuidString)")
            do {
                try manager.moveItem(at: item.from, to: temporary)
            } catch {
                rollBack()
                throw ToolError.invalidInput("Couldn’t rename “\(item.from.lastPathComponent)”. It may be open, moved or locked. No names were changed.")
            }
            parked.append((item, temporary))
        }
        for entry in parked {
            do {
                try manager.moveItem(at: entry.temporary, to: entry.item.to) // fails, never overwrites, if the name is taken
            } catch {
                rollBack()
                throw ToolError.invalidInput("Couldn’t use the name “\(entry.item.to.lastPathComponent)”. It may be taken or too long. No names were changed.")
            }
            done.append(entry)
        }
        return changes
    }

    /// Gives the files their old names back.
    public static func undo(_ items: [RenameItem]) throws {
        try apply(items.map { RenameItem(from: $0.to, to: $0.from) })
    }

    /// Finder doesn't allow "/" or ":" in a name, and a leading dot would hide the file.
    static func clean(_ name: String) -> String {
        var result = name.components(separatedBy: CharacterSet(charactersIn: "/:").union(.newlines)).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        while result.hasPrefix(".") { result.removeFirst() }
        return result
    }

    /// Mac disks treat "A.jpg" and "a.jpg" as the same file.
    private static func key(_ url: URL) -> String {
        url.standardizedFileURL.path.precomposedStringWithCanonicalMapping.lowercased()
    }

    private static func day(of file: URL) -> String {
        let values = try? file.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: values?.creationDate ?? values?.contentModificationDate ?? Date())
    }
}
