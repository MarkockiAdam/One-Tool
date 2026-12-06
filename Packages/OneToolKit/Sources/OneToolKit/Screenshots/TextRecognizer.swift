import CoreGraphics
import Foundation
import ImageIO
import Vision

/// One line of text found in an image.
public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    /// Normalized rectangle (0…1), origin at the top-left of the image.
    public let box: CGRect
    public let confidence: Float

    public init(text: String, box: CGRect, confidence: Float = 1) {
        self.text = text
        self.box = box
        self.confidence = confidence
    }
}

/// On-device text recognition (Apple Vision). Nothing leaves the Mac.
public enum TextRecognizer {
    public static func recognize(url: URL, fast: Bool = false) throws -> [RecognizedLine] {
        try recognize(image: try loadImage(url), fast: fast)
    }

    public static func recognize(image: CGImage, fast: Bool = false) throws -> [RecognizedLine] {
        try observations(in: image, fast: fast).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return RecognizedLine(text: candidate.string, box: topLeft(observation.boundingBox), confidence: candidate.confidence)
        }
        .sorted(by: readingOrder)
    }

    /// All text, line by line, in reading order.
    public static func plainText(_ lines: [RecognizedLine]) -> String {
        lines.map(\.text).joined(separator: "\n")
    }

    // MARK: Internals shared with the sensitive-data detector

    static func observations(in image: CGImage, fast: Bool) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        request.usesLanguageCorrection = !fast
        request.automaticallyDetectsLanguage = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        return request.results ?? []
    }

    static func loadImage(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ToolError.unreadable(url.lastPathComponent)
        }
        return image
    }

    /// Vision uses a bottom-left origin; everything else in One Tool uses top-left.
    static func topLeft(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }

    static func readingOrder(_ a: RecognizedLine, _ b: RecognizedLine) -> Bool {
        // Same visual row if vertical centres are within half a line height.
        let tolerance = min(a.box.height, b.box.height) / 2
        if abs(a.box.midY - b.box.midY) > tolerance { return a.box.midY < b.box.midY }
        return a.box.minX < b.box.minX
    }
}
