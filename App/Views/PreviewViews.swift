import AppKit
import OneToolKit
import ImageIO
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Which preview fits a result

enum ResultPreview: Equatable {
    /// The original and the new image, compared with a slider.
    case compare(before: URL, after: URL)
    /// The pages of a new PDF, in a row.
    case pages(URL)

    init?(_ result: JobResult) {
        guard !result.isError, result.files.count == 1, let file = result.files.first else { return nil }
        if Self.isPDF(file) {
            self = .pages(file)
        } else if let source = result.source, source != file, Self.isImage(source), Self.isImage(file) {
            self = .compare(before: source, after: file)
        } else {
            return nil
        }
    }

    private static func type(of url: URL) -> UTType? {
        (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType) ?? UTType(filenameExtension: url.pathExtension)
    }

    static func isImage(_ url: URL) -> Bool { type(of: url)?.conforms(to: .image) == true }
    static func isPDF(_ url: URL) -> Bool { type(of: url)?.conforms(to: .pdf) == true }
}

/// The preview under the Done banner: before/after for images, a page strip for PDFs.
struct ResultPreviewView: View {
    let preview: ResultPreview

    var body: some View {
        switch preview {
        case .compare(let before, let after):
            BeforeAfterView(before: before, after: after)
        case .pages(let url):
            PDFPageStrip(url: url)
        }
    }
}

// MARK: - Before / after

/// The original on the left, the new file on the right. Drag the handle (or use the arrow keys) to compare.
struct BeforeAfterView: View {
    let before: URL
    let after: URL

    @State private var beforeImage: NSImage?
    @State private var afterImage: NSImage?
    @State private var split: CGFloat = 0.5
    @State private var failed = false
    @FocusState private var isFocused: Bool

    private let height: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text("Before and after")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("Drag the handle to compare")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            stage
        }
        .task(id: [before, after]) { await load() }
    }

    @ViewBuilder private var stage: some View {
        if let beforeImage, let afterImage {
            GeometryReader { proxy in
                let box = fittedRect(for: afterImage.size, in: proxy.size)
                ZStack(alignment: .topLeading) {
                    Image(nsImage: beforeImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: box.width, height: box.height)
                    Image(nsImage: afterImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: box.width, height: box.height)
                        .mask(alignment: .trailing) {
                            Rectangle().frame(width: box.width * (1 - split))
                        }
                    // Each label fades once its side is too narrow to hold it.
                    tag("Before", size: before)
                        .padding(Theme.Space.s)
                        .opacity(box.width * split > 130 ? 1 : 0)
                    tag("After", size: after)
                        .padding(Theme.Space.s)
                        .frame(width: box.width, alignment: .trailing)
                        .opacity(box.width * (1 - split) > 130 ? 1 : 0)
                    handle(height: box.height)
                        .offset(x: box.width * split - 14)
                }
                .frame(width: box.width, height: box.height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    split = min(max(value.location.x / max(box.width, 1), 0), 1)
                })
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .frame(height: height)
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(.leftArrow) { split = max(split - 0.05, 0); return .handled }
            .onKeyPress(.rightArrow) { split = min(split + 0.05, 1); return .handled }
            .animation(.easeOut(duration: 0.15), value: split > 0.2 && split < 0.8)
            .accessibilityElement()
            .accessibilityLabel("Before and after comparison")
            .accessibilityValue("\(Int(split * 100)) percent before")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: split = min(split + 0.1, 1)
                case .decrement: split = max(split - 0.1, 0)
                @unknown default: break
                }
            }
        } else {
            RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(Theme.well)
                .frame(height: height)
                .overlay {
                    if failed {
                        Text("No preview for this file")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondaryInk)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
        }
    }

    private func tag(_ title: String, size url: URL) -> some View {
        Text("\(title) · \(FileInfo.formatted(FileInfo.size(of: url)))")
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.regularMaterial))
    }

    private func handle(height: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(Theme.surface)
                .frame(width: 2, height: height)
                .shadow(color: .black.opacity(0.25), radius: 2)
            Circle()
                .fill(Theme.surface)
                .frame(width: 28, height: 28)
                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                .overlay(
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                )
        }
        .frame(width: 28, height: height)
        .onHover { inside in
            if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
        }
    }

    private func fittedRect(for size: CGSize, in container: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return container }
        let scale = min(container.width / size.width, container.height / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    private func load() async {
        async let first = PreviewImage.load(before, maxPixels: 1600)
        async let second = PreviewImage.load(after, maxPixels: 1600)
        let (old, new) = await (first, second)
        // A crop changes the shape; a side-by-side slider would then mislead, so only compare like with like.
        guard let old, let new, abs(old.size.width / old.size.height - new.size.width / new.size.height) < 0.03 else {
            failed = true
            return
        }
        beforeImage = old
        afterImage = new
    }
}

enum PreviewImage {
    /// A downscaled, upright copy of an image file, made off the main thread.
    static func load(_ url: URL, maxPixels: Int) async -> NSImage? {
        await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }.value.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
    }
}

// MARK: - PDF pages

/// Every page of a new PDF in one row, so you can check order and rotation at a glance.
struct PDFPageStrip: View {
    let url: URL
    @State private var pages: [NSImage] = []
    @State private var pageCount = 0
    @State private var isLocked = false

    private static let limit = 40

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text(pageCount == 1 ? "1 page" : "\(pageCount) pages")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button("Open") { NSWorkspace.shared.open(url) }
                    .buttonStyle(TextLinkStyle())
                    .font(.system(size: 12))
            }
            if isLocked {
                Label("This PDF is locked. Open it with the password to see the pages.", systemImage: "lock")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(alignment: .bottom, spacing: Theme.Space.m) {
                        ForEach(Array(pages.enumerated()), id: \.offset) { index, image in
                            VStack(spacing: 4) {
                                Image(nsImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 150)
                                    .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                                Text("\(index + 1)")
                                    .font(.system(size: 11))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondaryInk)
                            }
                        }
                        if pageCount > pages.count, !pages.isEmpty {
                            Text("+\(pageCount - pages.count) more")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.secondaryInk)
                                .frame(height: 150)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 2)
                }
                .frame(height: 180)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Pages of \(url.lastPathComponent): \(pageCount)")
            }
        }
        .task(id: url) { await load() }
    }

    private func load() async {
        let result = await Task.detached(priority: .userInitiated) { () -> (Int, Bool, [CGImage]) in
            guard let document = PDFDocument(url: url) else { return (0, false, []) }
            if document.isLocked { return (document.pageCount, true, []) }
            return withExtendedLifetime(document) {
                let count = document.pageCount
                let images = (0..<min(count, Self.limit)).compactMap { index -> CGImage? in
                    guard let page = document.page(at: index) else { return nil }
                    return page.thumbnail(of: NSSize(width: 240, height: 300), for: .cropBox)
                        .cgImage(forProposedRect: nil, context: nil, hints: nil)
                }
                return (count, false, images)
            }
        }.value
        pageCount = result.0
        isLocked = result.1
        pages = result.2.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
    }
}
