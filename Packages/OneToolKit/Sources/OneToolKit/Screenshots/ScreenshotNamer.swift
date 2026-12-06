import Foundation

/// Turns the text visible in a screenshot into a short, descriptive file name.
public enum ScreenshotNamer {
    /// Words that appear in the macOS menu bar and window chrome; never good names on their own.
    static let chromeWords: Set<String> = [
        "file", "edit", "view", "window", "help", "go", "format", "tools", "insert", "history", "bookmarks",
        "profiles", "tab", "favorites", "develop", "navigate", "code", "run", "terminal", "selection", "shell",
        "finder", "safari", "chrome", "arrange", "share", "table", "slide", "play",
    ]

    /// Best guess at a 2–6 word title, or nil when there is no usable text.
    public static func suggestedTitle(from lines: [RecognizedLine], maxWords: Int = 6) -> String? {
        let candidates = lines.filter { isMeaningful($0) }
        guard !candidates.isEmpty else { return nil }

        // Big text near the top is usually the heading.
        func score(_ line: RecognizedLine) -> Double {
            Double(line.box.height) * 100 + (1 - Double(line.box.minY)) * 1.5 + Double(line.confidence)
        }
        guard let best = candidates.max(by: { score($0) < score($1) }) else { return nil }

        var words = cleanWords(best.text)
        if words.count < 3 {
            // Add words from the following lines (reading order) for context.
            let after = candidates.drop { $0 != best }.dropFirst()
            for line in after where words.count < 3 {
                words += cleanWords(line.text)
            }
        }
        return cleanTitle(words.prefix(maxWords).joined(separator: " "))
    }

    /// Normalizes any title (including one written by Apple Intelligence) into a safe file-name stem.
    public static func cleanTitle(_ raw: String, maxLength: Int = 60) -> String? {
        var title = raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”‘’.`*#-"))
        title = sanitize(title)
        title = title.split(separator: " ").joined(separator: " ")
        if title.count > maxLength {
            let cut = title.prefix(maxLength)
            title = cut.split(separator: " ").dropLast().joined(separator: " ")
            if title.isEmpty { title = String(cut) }
        }
        guard title.count >= 2 else { return nil }
        return title.prefix(1).uppercased() + title.dropFirst()
    }

    /// "Quarterly Report (2026-12-06 19.52.10).png"
    public static func fileName(title: String?, date: Date, pathExtension: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let stamp = formatter.string(from: date)
        let stem = title.map { "\($0) (\(stamp))" } ?? "Screenshot \(stamp)"
        return pathExtension.isEmpty ? stem : "\(stem).\(pathExtension)"
    }

    /// Removes characters that are illegal or awkward in Finder file names.
    public static func sanitize(_ name: String) -> String {
        var result = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        result = result.filter { !$0.isNewline && $0 != "\0" }
        while result.hasPrefix(".") { result.removeFirst() }
        return result.trimmingCharacters(in: .whitespaces)
    }

    static func isMeaningful(_ line: RecognizedLine) -> Bool {
        let text = line.text.trimmingCharacters(in: .whitespaces)
        guard line.confidence >= 0.3, text.count >= 3 else { return false }
        let letters = text.filter(\.isLetter).count
        guard letters >= 3, Double(letters) / Double(text.count) >= 0.5 else { return false }
        // Clock and date stamps in the menu bar, e.g. "Sun Dec 6 7:52 PM".
        if text.range(of: #"\d{1,2}:\d{2}"#, options: .regularExpression) != nil && letters < 12 { return false }
        let words = text.lowercased().split(separator: " ").map(String.init)
        if !words.isEmpty && words.allSatisfy({ chromeWords.contains($0) }) { return false }
        return true
    }

    static func cleanWords(_ text: String) -> [String] {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "&'+-"))
        return text
            .components(separatedBy: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "|•·–—_/\\:;,()[]{}<>\"“”")))
            .map { String($0.unicodeScalars.filter { allowed.contains($0) }) }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-'+&")) }
            .filter { $0.count >= 2 || ($0.count == 1 && $0.first?.isNumber == true) }
    }
}

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Optional smarter names from Apple Intelligence (macOS 26+, Apple silicon, when the user has it on).
public enum SmartNamer {
    public static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    public static func title(forScreenText text: String) async -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard SystemLanguageModel.default.isAvailable else { return nil }
            let session = LanguageModelSession(instructions: """
                You name screenshot files. Read the text found in a screenshot and reply with ONLY a short, \
                specific title of 3 to 6 words describing what the screenshot shows. No quotes, no punctuation \
                at the end, no dates, no file extension.
                """)
            guard let response = try? await session.respond(to: "Text in the screenshot:\n\(trimmed.prefix(1500))") else {
                return nil
            }
            return ScreenshotNamer.cleanTitle(response.content)
        }
        #endif
        return nil
    }
}
