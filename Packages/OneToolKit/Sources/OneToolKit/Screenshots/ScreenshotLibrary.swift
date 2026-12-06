import Foundation
import ImageIO

/// Finding screenshots on disk.
public enum ScreenshotFolder {
    /// Where macOS saves screenshots (System Settings or Screenshot app → Options), default ~/Desktop.
    public static var systemLocation: URL {
        if let path = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !path.isEmpty {
            let expanded = (path as NSString).expandingTildeInPath
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory), isDirectory.boolValue {
                return URL(fileURLWithPath: expanded, isDirectory: true)
            }
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    /// Default home for tidied screenshots.
    public static var libraryRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Pictures", isDirectory: true)
            .appendingPathComponent("Screenshots", isDirectory: true)
    }

    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "pdf"]

    /// File-name prefixes macOS uses in common languages.
    static let namePrefixes = [
        "Screenshot ", "Screen Shot ", "Bildschirmfoto ", "Capture d’écran ", "Capture d'écran ", "Zrzut ekranu ",
        "Captura de pantalla ", "Schermafbeelding ", "Istantanea ", "Captura de Tela ", "Skärmavbild ", "Снимок экрана ",
    ]

    /// True for files macOS (or One Tool) created as screenshots.
    public static func isScreenshot(_ url: URL) -> Bool {
        guard imageExtensions.contains(url.pathExtension.lowercased()), !url.lastPathComponent.hasPrefix(".") else { return false }
        if namePrefixes.contains(where: { url.lastPathComponent.hasPrefix($0) }) { return true }
        // macOS stamps every screenshot's EXIF "UserComment" with "Screenshot".
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let comment = exif[kCGImagePropertyExifUserComment] as? String else { return false }
        return comment == "Screenshot"
    }

    /// Screenshots directly inside `folder` (not sub-folders), newest first.
    public static func screenshots(in folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.creationDateKey, .isRegularFileKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                   options: [.skipsHiddenFiles])) ?? []
        return items
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true && isScreenshot($0) }
            .sorted { creationDate(of: $0) > creationDate(of: $1) }
    }

    public static func creationDate(of url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }
}

/// What One Tool remembers about a screenshot: where it is, and the text inside it (for search).
public struct ScreenshotRecord: Codable, Identifiable, Equatable, Sendable {
    public var path: String
    public var text: String
    public var title: String?
    public var created: Date
    public var renamed: Bool

    public var id: String { path }
    public var url: URL { URL(fileURLWithPath: path) }
    public var name: String { url.lastPathComponent }

    public init(path: String, text: String, title: String?, created: Date, renamed: Bool) {
        self.path = path
        self.text = text
        self.title = title
        self.created = created
        self.renamed = renamed
    }
}

public enum ScreenshotSearch {
    /// Every word of the query must appear in the name or the text. Case and accents are ignored.
    public static func filter(_ records: [ScreenshotRecord], query: String) -> [ScreenshotRecord] {
        let tokens = normalize(query).split(separator: " ").map(String.init)
        guard !tokens.isEmpty else { return records }
        return records
            .compactMap { record -> (ScreenshotRecord, Int)? in
                let name = normalize(record.name + " " + (record.title ?? ""))
                let body = normalize(record.text)
                var score = 0
                for token in tokens {
                    if name.contains(token) { score += 3 } else if body.contains(token) { score += 1 } else { return nil }
                }
                return (record, score)
            }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.created > $1.0.created }
            .map { $0.0 }
    }

    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "\n", with: " ")
    }
}

/// Reads, names and (optionally) renames one screenshot.
public enum ScreenshotProcessor {
    public static func process(_ url: URL, rename: Bool, useSmartNames: Bool) async throws -> ScreenshotRecord {
        let lines = try TextRecognizer.recognize(url: url)
        let text = TextRecognizer.plainText(lines)
        var title: String?
        if useSmartNames { title = await SmartNamer.title(forScreenText: text) }
        if title == nil { title = ScreenshotNamer.suggestedTitle(from: lines) }
        let created = ScreenshotFolder.creationDate(of: url)

        var finalURL = url
        if rename, let title {
            finalURL = try renamed(url, title: title, date: created == .distantPast ? Date() : created)
        }
        return ScreenshotRecord(path: finalURL.path, text: text, title: title, created: created, renamed: rename && title != nil)
    }

    /// Renames in place without overwriting anything. Returns the new location.
    public static func renamed(_ url: URL, title: String, date: Date) throws -> URL {
        let name = ScreenshotNamer.fileName(title: title, date: date, pathExtension: "")
        let target = OutputNaming.uniqueURL(in: url.deletingLastPathComponent(), baseName: name, pathExtension: url.pathExtension)
        guard target.lastPathComponent != url.lastPathComponent else { return url }
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }
}

/// The saved list of known screenshots (a small JSON file in Application Support).
public struct ScreenshotIndexStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static var standard: ScreenshotIndexStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("One Tool", isDirectory: true)
        return ScreenshotIndexStore(fileURL: base.appendingPathComponent("screenshots.json"))
    }

    public func load() -> [ScreenshotRecord] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ScreenshotRecord].self, from: data)) ?? []
    }

    public func save(_ records: [ScreenshotRecord]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(records).write(to: fileURL, options: .atomic)
    }
}

/// Moves screenshots off the Desktop into tidy monthly folders, with undo.
public struct FileMove: Codable, Equatable, Sendable {
    public let from: String
    public let to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }
}

public enum DesktopCleanup {
    public static func plan(from folder: URL, to root: URL = ScreenshotFolder.libraryRoot) -> [FileMove] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM"
        return ScreenshotFolder.screenshots(in: folder).map { url in
            let month = formatter.string(from: ScreenshotFolder.creationDate(of: url) == .distantPast ? Date() : ScreenshotFolder.creationDate(of: url))
            return FileMove(from: url.path, to: root.appendingPathComponent(month).appendingPathComponent(url.lastPathComponent).path)
        }
    }

    /// Performs the moves (never overwriting) and returns what actually happened, for undo.
    public static func apply(_ moves: [FileMove]) throws -> [FileMove] {
        var done: [FileMove] = []
        for move in moves {
            let source = URL(fileURLWithPath: move.from)
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            let wanted = URL(fileURLWithPath: move.to)
            try FileManager.default.createDirectory(at: wanted.deletingLastPathComponent(), withIntermediateDirectories: true)
            let target = OutputNaming.uniqueURL(in: wanted.deletingLastPathComponent(),
                                                baseName: wanted.deletingPathExtension().lastPathComponent,
                                                pathExtension: wanted.pathExtension)
            try FileManager.default.moveItem(at: source, to: target)
            done.append(FileMove(from: source.path, to: target.path))
        }
        return done
    }

    /// Puts files back where they were.
    @discardableResult
    public static func undo(_ moves: [FileMove]) throws -> Int {
        var restored = 0
        for move in moves.reversed() {
            let current = URL(fileURLWithPath: move.to)
            guard FileManager.default.fileExists(atPath: current.path) else { continue }
            let original = URL(fileURLWithPath: move.from)
            let target = OutputNaming.uniqueURL(in: original.deletingLastPathComponent(),
                                                baseName: original.deletingPathExtension().lastPathComponent,
                                                pathExtension: original.pathExtension)
            try FileManager.default.moveItem(at: current, to: target)
            restored += 1
        }
        return restored
    }
}
