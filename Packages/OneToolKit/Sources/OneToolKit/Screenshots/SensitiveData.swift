import CoreGraphics
import CoreImage
import Foundation
import Vision

public enum SensitiveKind: String, CaseIterable, Sendable {
    case secret, card, iban, email, ipAddress, phone

    public var displayName: String {
        switch self {
        case .secret: return "API key / token"
        case .card: return "Card number"
        case .iban: return "Bank account (IBAN)"
        case .email: return "Email address"
        case .ipAddress: return "IP address"
        case .phone: return "Phone number"
        }
    }
}

public struct SensitiveMatch: Sendable, Equatable {
    public let kind: SensitiveKind
    public let text: String
    /// Normalized rectangle (0…1), origin top-left.
    public let box: CGRect
}

/// Finds private information in text and images so it can be hidden before sharing.
public enum SensitiveDataDetector {
    private static let patterns: [(SensitiveKind, String)] = [
        (.secret, #"(?:sk-[A-Za-z0-9_\-]{16,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9\-]{10,}|AIza[0-9A-Za-z_\-]{30,})"#),
        (.iban, #"\b[A-Z]{2}\d{2}(?:[ ]?[A-Z0-9]){11,30}\b"#),
        (.card, #"(?<!\d)(?:\d[ \-]?){12,18}\d(?!\d)"#),
        (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
        (.ipAddress, #"\b(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\b"#),
    ]

    /// Sensitive pieces of a string, without overlaps (most specific kind wins).
    public static func matches(in text: String, kinds: Set<SensitiveKind> = Set(SensitiveKind.allCases)) -> [(kind: SensitiveKind, range: Range<String.Index>)] {
        var found: [(SensitiveKind, Range<String.Index>)] = []
        func overlaps(_ range: Range<String.Index>) -> Bool { found.contains { $0.1.overlaps(range) } }
        let whole = NSRange(text.startIndex..., in: text)

        for (kind, pattern) in patterns where kinds.contains(kind) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for result in regex.matches(in: text, range: whole) {
                guard let range = Range(result.range, in: text), !overlaps(range) else { continue }
                let value = String(text[range])
                if kind == .card && !passesLuhn(value) { continue }
                if kind == .iban && !isValidIBAN(value) { continue }
                found.append((kind, range))
            }
        }
        if kinds.contains(.phone), let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue) {
            for result in detector.matches(in: text, range: whole) {
                guard let range = Range(result.range, in: text), !overlaps(range) else { continue }
                if text[range].filter(\.isNumber).count >= 7 { found.append((.phone, range)) }
            }
        }
        return found.sorted { $0.1.lowerBound < $1.1.lowerBound }.map { (kind: $0.0, range: $0.1) }
    }

    /// Reads the image and returns where each sensitive item is.
    public static func detect(in image: CGImage, kinds: Set<SensitiveKind> = Set(SensitiveKind.allCases)) throws -> [SensitiveMatch] {
        var results: [SensitiveMatch] = []
        for observation in try TextRecognizer.observations(in: image, fast: false) {
            guard let candidate = observation.topCandidates(1).first else { continue }
            for match in matches(in: candidate.string, kinds: kinds) {
                let rect = (try? candidate.boundingBox(for: match.range))?.boundingBox ?? observation.boundingBox
                results.append(SensitiveMatch(kind: match.kind, text: String(candidate.string[match.range]),
                                              box: TextRecognizer.topLeft(rect)))
            }
        }
        return results
    }

    public static func detect(in url: URL, kinds: Set<SensitiveKind> = Set(SensitiveKind.allCases)) throws -> [SensitiveMatch] {
        try detect(in: try TextRecognizer.loadImage(url), kinds: kinds)
    }

    static func passesLuhn(_ value: String) -> Bool {
        let digits = value.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else { return false }
        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            if index % 2 == 1 {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
        }
        return sum % 10 == 0
    }

    static func isValidIBAN(_ value: String) -> Bool {
        let compact = value.replacingOccurrences(of: " ", with: "").uppercased()
        guard (15...34).contains(compact.count) else { return false }
        let rearranged = compact.dropFirst(4) + compact.prefix(4)
        var remainder = 0
        for character in rearranged {
            let number: Int
            if let digit = character.wholeNumberValue { number = digit }
            else if let ascii = character.asciiValue, character.isLetter { number = Int(ascii) - 55 }
            else { return false }
            for digit in String(number) {
                remainder = (remainder * 10 + digit.wholeNumberValue!) % 97
            }
        }
        return remainder == 1
    }
}
