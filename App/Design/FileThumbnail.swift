import AppKit
import QuickLookThumbnailing
import SwiftUI

/// Quick Look thumbnails (the same previews Finder shows), cached in memory.
@MainActor
final class ThumbnailStore {
    static let shared = ThumbnailStore()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 400
    }

    func image(for url: URL, side: CGFloat) async -> NSImage? {
        let key = "\(url.path)#\(Int(side))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: scale, representationTypes: .thumbnail)
        guard let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else {
            return nil
        }
        let image = representation.nsImage
        cache.setObject(image, forKey: key)
        return image
    }
}

/// A file's real preview, or its Finder icon while the preview loads (or if there is none).
struct FileThumbnail: View {
    let url: URL
    let side: CGFloat
    @State private var image: NSImage?

    init(url: URL, side: CGFloat = 88) {
        self.url = url
        self.side = side
    }

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .scaledToFit()
                    .padding(side * 0.1)
            }
        }
        .frame(width: side, height: side)
        .task(id: url) {
            image = await ThumbnailStore.shared.image(for: url, side: side)
        }
        .accessibilityHidden(true)
    }
}
