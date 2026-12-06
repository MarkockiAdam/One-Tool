import Foundation

/// Parses page selections people type, like "1-3, 5, 8-" (1-based, inclusive).
public enum PageRanges {
    public static func parse(_ text: String, pageCount: Int) throws -> [ClosedRange<Int>] {
        let parts = text
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .split(whereSeparator: { $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else {
            throw ToolError.invalidInput("Type the pages you want, for example 1-3, 5, 8-.")
        }
        guard pageCount > 0 else { throw ToolError.invalidInput("This PDF has no pages.") }

        return try parts.map { part in
            let bounds = part.split(separator: "-", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let lower: Int
            let upper: Int
            switch bounds.count {
            case 1:
                guard let page = Int(bounds[0]) else { throw invalid(part) }
                lower = page; upper = page
            case 2:
                lower = bounds[0].isEmpty ? 1 : (Int(bounds[0]) ?? -1)
                upper = bounds[1].isEmpty ? pageCount : (Int(bounds[1]) ?? -1)
            default:
                throw invalid(part)
            }
            guard lower >= 1, upper >= lower else { throw invalid(part) }
            guard upper <= pageCount else {
                throw ToolError.invalidInput("“\(part)” goes past the last page (this PDF has \(pageCount) pages).")
            }
            return lower...upper
        }
    }

    public static func label(_ range: ClosedRange<Int>) -> String {
        range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)-\(range.upperBound)"
    }

    private static func invalid(_ part: String) -> ToolError {
        .invalidInput("“\(part)” isn’t a valid page range. Use numbers like 1-3, 5, 8-.")
    }
}
