import OneToolKit
import SwiftUI
import UniformTypeIdentifiers

enum ToolCategory: String, CaseIterable, Identifiable {
    case screenshots, images, pdf, media, files

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenshots: return "Screenshots"
        case .images: return "Images"
        case .pdf: return "PDF"
        case .media: return "Video & Audio"
        case .files: return "Files & Archives"
        }
    }

    var symbol: String {
        switch self {
        case .screenshots: return "camera.viewfinder"
        case .images: return "photo"
        case .pdf: return "doc.richtext"
        case .media: return "film"
        case .files: return "folder"
        }
    }

    var color: Color {
        switch self {
        case .screenshots: return .teal
        case .images: return .orange
        case .pdf: return .red
        case .media: return .purple
        case .files: return .blue
        }
    }

    var tools: [ToolID] { ToolID.allCases.filter { $0.category == self } }
}

enum ToolID: String, CaseIterable, Identifiable {
    case screenshotLibrary, markup, copyText, cleanDesktop
    case imageCompress, imageConvert, imageResize, imageCrop
    case pdfMerge, imagesToPDF, pdfSplit, pdfCompress, pdfToImages
    case videoCompress, extractAudio
    case zip, unzip, splitFile, joinFiles

    var id: String { rawValue }

    var category: ToolCategory {
        switch self {
        case .screenshotLibrary, .markup, .copyText, .cleanDesktop: return .screenshots
        case .imageCompress, .imageConvert, .imageResize, .imageCrop: return .images
        case .pdfMerge, .imagesToPDF, .pdfSplit, .pdfCompress, .pdfToImages: return .pdf
        case .videoCompress, .extractAudio: return .media
        case .zip, .unzip, .splitFile, .joinFiles: return .files
        }
    }

    var title: String {
        switch self {
        case .screenshotLibrary: return "Screenshot Library"
        case .markup: return "Mark Up & Redact"
        case .copyText: return "Copy Text from Image"
        case .cleanDesktop: return "Clean Up Desktop"
        case .imageCompress: return "Compress Images"
        case .imageConvert: return "Convert Images"
        case .imageResize: return "Resize Images"
        case .imageCrop: return "Crop Image"
        case .pdfMerge: return "Merge PDFs"
        case .imagesToPDF: return "Images to PDF"
        case .pdfSplit: return "Split PDF"
        case .pdfCompress: return "Compress PDF"
        case .pdfToImages: return "PDF to Images"
        case .videoCompress: return "Compress Video"
        case .extractAudio: return "Extract Audio"
        case .zip: return "Zip Files"
        case .unzip: return "Unzip / Extract"
        case .splitFile: return "Split Large File"
        case .joinFiles: return "Join Split Files"
        }
    }

    var subtitle: String {
        switch self {
        case .screenshotLibrary: return "Every screenshot, named for what’s in it and searchable by its text."
        case .markup: return "Arrows, boxes, highlights, text — and hide private info automatically."
        case .copyText: return "Grab the text from any screenshot, photo or scan."
        case .cleanDesktop: return "Move screenshots off your Desktop into tidy monthly folders."
        case .imageCompress: return "Make photos smaller for email, uploads and storage."
        case .imageConvert: return "HEIC, PNG, JPEG, TIFF, GIF, BMP — in any direction."
        case .imageResize: return "Resize to a size or percentage, optionally crop to a ratio."
        case .imageCrop: return "Drag to crop one image precisely."
        case .pdfMerge: return "Combine PDFs and images into one PDF, in your order."
        case .imagesToPDF: return "Turn photos or scans into a single PDF."
        case .pdfSplit: return "Split into pages, chunks or custom ranges."
        case .pdfCompress: return "Shrink PDFs to fit upload limits."
        case .pdfToImages: return "Save every page as PNG or JPEG."
        case .videoCompress: return "Re-encode videos with the Mac’s hardware encoder."
        case .extractAudio: return "Save the sound of a video as an .m4a file."
        case .zip: return "Bundle files and folders into a .zip."
        case .unzip: return "Open zip, 7z, rar, tar.gz and more."
        case .splitFile: return "Cut a huge file into parts (.001, .002…)."
        case .joinFiles: return "Rebuild a file from its .001, .002… parts."
        }
    }

    var symbol: String {
        switch self {
        case .screenshotLibrary: return "photo.on.rectangle.angled"
        case .markup: return "pencil.tip.crop.circle"
        case .copyText: return "text.viewfinder"
        case .cleanDesktop: return "sparkles"
        case .imageCompress: return "arrow.down.right.and.arrow.up.left"
        case .imageConvert: return "arrow.triangle.2.circlepath"
        case .imageResize: return "arrow.up.left.and.arrow.down.right"
        case .imageCrop: return "crop"
        case .pdfMerge: return "doc.on.doc"
        case .imagesToPDF: return "photo.on.rectangle"
        case .pdfSplit: return "scissors"
        case .pdfCompress: return "doc.zipper"
        case .pdfToImages: return "photo.stack"
        case .videoCompress: return "film"
        case .extractAudio: return "waveform"
        case .zip: return "archivebox"
        case .unzip: return "shippingbox"
        case .splitFile: return "square.split.2x1"
        case .joinFiles: return "link"
        }
    }

    var keywords: [String] {
        switch self {
        case .screenshotLibrary: return ["screenshot", "capture", "search", "rename", "organize", "find"]
        case .markup: return ["annotate", "arrow", "redact", "blur", "hide", "privacy", "highlight", "screenshot"]
        case .copyText: return ["ocr", "text", "recognize", "scan", "copy", "extract"]
        case .cleanDesktop: return ["tidy", "organize", "desktop", "screenshots", "move", "clutter"]
        case .imageCompress: return ["shrink", "reduce", "optimize", "photo", "jpg", "smaller"]
        case .imageConvert: return ["heic", "png", "jpg", "jpeg", "format", "change", "photo"]
        case .imageResize: return ["scale", "dimensions", "pixels", "photo", "instagram"]
        case .imageCrop: return ["cut", "trim", "photo", "square"]
        case .pdfMerge: return ["combine", "join", "append"]
        case .imagesToPDF: return ["scan", "photo", "convert", "jpg to pdf"]
        case .pdfSplit: return ["pages", "extract", "separate", "cut"]
        case .pdfCompress: return ["shrink", "reduce", "smaller", "upload"]
        case .pdfToImages: return ["png", "jpg", "export", "pages", "convert"]
        case .videoCompress: return ["mp4", "mov", "shrink", "convert", "hevc", "h264"]
        case .extractAudio: return ["sound", "m4a", "music", "mp3"]
        case .zip: return ["compress", "archive", "bundle"]
        case .unzip: return ["extract", "decompress", "rar", "7z", "archive"]
        case .splitFile: return ["chunk", "parts", "large", "email", "usb"]
        case .joinFiles: return ["merge", "parts", "combine", "001"]
        }
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return title.lowercased().contains(q) || subtitle.lowercased().contains(q)
            || category.title.lowercased().contains(q) || keywords.contains { $0.contains(q) }
    }

    /// Tools that work on files you drop in (the home screen suggests only these).
    var acceptsDroppedFiles: Bool {
        self != .screenshotLibrary && self != .cleanDesktop
    }

    var inputPolicy: InputPolicy {
        switch self {
        case .screenshotLibrary, .cleanDesktop:
            return InputPolicy(types: [.image], hint: "Drop screenshots")
        case .markup:
            return InputPolicy(types: [.image], allowsMultiple: false, hint: "Drop a screenshot or image")
        case .copyText:
            return InputPolicy(types: [.image], hint: "Drop screenshots, photos or scans")
        case .imageCompress, .imageConvert, .imageResize:
            return InputPolicy(types: [.image], hint: "Drop images or folders of images")
        case .imageCrop:
            return InputPolicy(types: [.image], allowsMultiple: false, hint: "Drop one image")
        case .pdfMerge:
            return InputPolicy(types: [.pdf, .image], isOrdered: true, hint: "Drop PDFs and images, then put them in order")
        case .imagesToPDF:
            return InputPolicy(types: [.image], isOrdered: true, hint: "Drop images, then put them in order")
        case .pdfSplit, .pdfCompress, .pdfToImages:
            return InputPolicy(types: [.pdf], hint: "Drop PDF files")
        case .videoCompress:
            return InputPolicy(types: [.movie], extensions: MediaTools.videoExtensions, hint: "Drop videos (MOV, MP4, M4V)")
        case .extractAudio:
            return InputPolicy(types: [.audiovisualContent], hint: "Drop videos or audio files")
        case .zip:
            return InputPolicy(types: [.item], acceptsFolders: true, expandsFolders: false, hint: "Drop files and folders")
        case .unzip:
            return InputPolicy(types: [], custom: { ArchiveTools.canExtract($0) }, hint: "Drop .zip, .7z, .rar, .tar.gz… archives")
        case .splitFile:
            return InputPolicy(types: [.item], expandsFolders: false, hint: "Drop a large file")
        case .joinFiles:
            return InputPolicy(types: [], custom: { FileSplitter.isPart($0) },
                               groupKey: { $0.deletingPathExtension().path }, hint: "Drop any part (.001, .002…) of a split file")
        }
    }
}
