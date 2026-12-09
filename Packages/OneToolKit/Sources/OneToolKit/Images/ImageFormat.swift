import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageFormat: String, CaseIterable, Identifiable, Sendable {
    case jpeg, png, heic, avif, tiff, gif, bmp

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .heic: return "HEIC"
        case .avif: return "AVIF"
        case .tiff: return "TIFF"
        case .gif: return "GIF"
        case .bmp: return "BMP"
        }
    }

    public var utType: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .avif: return UTType("public.avif") ?? .image
        case .tiff: return .tiff
        case .gif: return .gif
        case .bmp: return .bmp
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .heic: return "heic"
        case .avif: return "avif"
        case .tiff: return "tiff"
        case .gif: return "gif"
        case .bmp: return "bmp"
        }
    }

    /// Lossy formats respect the quality slider.
    public var isLossy: Bool { self == .jpeg || self == .heic || self == .avif }

    public var supportsTransparency: Bool {
        switch self {
        case .png, .heic, .avif, .tiff, .gif: return true
        case .jpeg, .bmp: return false
        }
    }

    /// Formats this Mac can actually encode (HEIC depends on the OS/hardware).
    public static var writable: [ImageFormat] {
        let identifiers = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        return allCases.filter { identifiers.contains($0.utType.identifier) }
    }

    public init?(utType: UTType) {
        guard let match = ImageFormat.allCases.first(where: { utType.conforms(to: $0.utType) }) else { return nil }
        self = match
    }
}
