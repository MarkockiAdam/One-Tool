import CoreGraphics
import Foundation

public enum ImageJoinDirection: String, CaseIterable, Identifiable, Sendable {
    case sideBySide, stacked
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .sideBySide: return "Side by side"
        case .stacked: return "One under another"
        }
    }
}

/// Puts several images into one picture.
public enum ImageJoiner {
    /// Past this the file is too big for most apps to open, so the result is made smaller.
    static let maxSide = 30_000.0
    static let maxPixels = 150_000_000.0

    /// The images are scaled to the same height (side by side) or width (stacked), so the edges line up.
    /// `gap` is a share of that shared side, e.g. 0.03. The result is a PNG when an image is a PNG, otherwise a JPEG.
    public static func join(_ inputs: [URL], direction: ImageJoinDirection, gap: Double = 0, name: String = "Joined",
                            outputFolder: URL? = nil) throws -> URL {
        guard inputs.count >= 2 else { throw ToolError.invalidInput("Add at least two images to join.") }
        let sizes = try inputs.map { url -> CGSize in
            guard let size = ImageProcessor.uprightPixelSize(of: url), size.width > 0, size.height > 0 else {
                throw ToolError.unreadable(url.lastPathComponent)
            }
            return size
        }
        let sideways = direction == .sideBySide
        let shared = sizes.map { sideways ? $0.height : $0.width }.max()!
        let space = shared * min(max(gap, 0), 0.5)
        let lengths = sizes.map { sideways ? $0.width / $0.height * shared : $0.height / $0.width * shared }
        let total = lengths.reduce(0, +) + space * Double(inputs.count - 1)
        let scale = min(1, maxSide / max(total, shared), (maxPixels / (total * shared)).squareRoot())

        // Whole pixels, so no faint line shows where two images meet.
        let side = max(1, Int((shared * scale).rounded()))
        let gapPixels = Int((space * scale).rounded())
        let pieces = lengths.map { max(1, Int(($0 * scale).rounded())) }
        let length = pieces.reduce(0, +) + gapPixels * (inputs.count - 1)
        let width = sideways ? length : side, height = sideways ? side : length
        guard let context = ImageFile.context(width: width, height: height) else {
            throw ToolError.invalidInput("These images are too big to join. Make them smaller first.")
        }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        var position = 0
        for (url, piece) in zip(inputs, pieces) {
            try autoreleasepool {
                let image = try ImageFile.loadUpright(url).image
                context.draw(image, in: sideways
                             ? CGRect(x: position, y: 0, width: piece, height: side)
                             : CGRect(x: 0, y: height - position - piece, width: side, height: piece))
            }
            position += piece + gapPixels
        }
        let format: ImageFormat = inputs.contains { $0.pathExtension.lowercased() == "png" } ? .png : .jpeg
        let folder = outputFolder ?? inputs[0].deletingLastPathComponent()
        let output = OutputNaming.uniqueURL(in: folder, baseName: name, pathExtension: format.fileExtension)
        guard let result = context.makeImage() else { throw ToolError.writeFailed(output.lastPathComponent) }
        try ImageProcessor.write(result, to: output, format: format, quality: 0.92, metadata: [:])
        return output
    }
}
