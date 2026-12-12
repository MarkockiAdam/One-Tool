import OneToolKit
import SwiftUI
import UniformTypeIdentifiers

enum ToolCategory: String, CaseIterable, Identifiable {
    case screenshots, images, pdf, media, files, utilities

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenshots: return "Screenshots"
        case .images: return "Images"
        case .pdf: return "PDF"
        case .media: return "Video & Audio"
        case .files: return "Files & Archives"
        case .utilities: return "Utilities"
        }
    }

    var symbol: String {
        switch self {
        case .screenshots: return "camera.viewfinder"
        case .images: return "photo"
        case .pdf: return "doc.richtext"
        case .media: return "film"
        case .files: return "folder"
        case .utilities: return "wrench.and.screwdriver"
        }
    }

    var color: Color {
        switch self {
        case .screenshots: return .teal
        case .images: return .orange
        case .pdf: return .red
        case .media: return .purple
        case .files: return .blue
        case .utilities: return .indigo
        }
    }

    var tools: [ToolID] { ToolID.allCases.filter { $0.category == self } }
}

enum ToolID: String, CaseIterable, Identifiable {
    case screenshotLibrary, markup, screenshotFrame, copyText, cleanDesktop
    case imageCompress, imageConvert, imageResize, imageCrop, imageRotate, removeBackground, removePhotoInfo, blurFaces,
         imageWatermark, imagesToGIF, imageJoin
    case pdfMerge, imagesToPDF, pdfOrganize, pdfSign, pdfRedact, pdfSplit, pdfCompress, pdfToImages, pdfToText, pdfStamp, pdfRotate,
         pdfProtect, pdfUnlock
    case videoCompress, trimMedia, videoToGIF, extractAudio, transcribe, downloadVideo
    case fitToSize, batchRename, findDuplicates, zip, unzip, splitFile, joinFiles
    case qrMake, qrRead, checksum

    var id: String { rawValue }

    var category: ToolCategory {
        switch self {
        case .screenshotLibrary, .markup, .screenshotFrame, .copyText, .cleanDesktop: return .screenshots
        case .imageCompress, .imageConvert, .imageResize, .imageCrop, .imageRotate, .removeBackground, .removePhotoInfo, .blurFaces,
             .imageWatermark, .imagesToGIF, .imageJoin: return .images
        case .pdfMerge, .imagesToPDF, .pdfOrganize, .pdfSign, .pdfRedact, .pdfSplit, .pdfCompress, .pdfToImages,
             .pdfToText, .pdfStamp, .pdfRotate, .pdfProtect, .pdfUnlock: return .pdf
        case .videoCompress, .trimMedia, .videoToGIF, .extractAudio, .transcribe, .downloadVideo: return .media
        case .fitToSize, .batchRename, .findDuplicates, .zip, .unzip, .splitFile, .joinFiles: return .files
        case .qrMake, .qrRead, .checksum: return .utilities
        }
    }

    var title: String {
        switch self {
        case .screenshotLibrary: return "Screenshot Library"
        case .markup: return "Mark Up & Redact"
        case .screenshotFrame: return "Screenshot Background"
        case .copyText: return "Copy Text from Image"
        case .cleanDesktop: return "Clean Up Desktop"
        case .imageCompress: return "Compress Images"
        case .imageConvert: return "Convert Images"
        case .imageResize: return "Resize Images"
        case .imageCrop: return "Crop Image"
        case .imageRotate: return "Rotate & Flip"
        case .blurFaces: return "Blur Faces"
        case .imageWatermark: return "Watermark Images"
        case .imagesToGIF: return "Images to GIF"
        case .imageJoin: return "Join Images"
        case .pdfOrganize: return "Organize PDF"
        case .pdfSign: return "Sign PDF"
        case .pdfRedact: return "Redact PDF"
        case .batchRename: return "Batch Rename"
        case .findDuplicates: return "Find Duplicates"
        case .removeBackground: return "Remove Background"
        case .removePhotoInfo: return "Remove Location & Info"
        case .pdfMerge: return "Merge PDFs"
        case .imagesToPDF: return "Images to PDF"
        case .pdfSplit: return "Split PDF"
        case .pdfCompress: return "Compress PDF"
        case .pdfToImages: return "PDF to Images"
        case .videoCompress: return "Compress Video"
        case .extractAudio: return "Extract Audio"
        case .transcribe: return "Transcribe Speech"
        case .downloadVideo: return "Download Video"
        case .zip: return "Zip Files"
        case .unzip: return "Unzip / Extract"
        case .splitFile: return "Split Large File"
        case .joinFiles: return "Join Split Files"
        case .pdfToText: return "PDF to Text"
        case .pdfStamp: return "Watermark & Page Numbers"
        case .pdfRotate: return "Rotate PDF Pages"
        case .pdfProtect: return "Lock PDF with Password"
        case .pdfUnlock: return "Unlock PDF"
        case .trimMedia: return "Trim Video or Audio"
        case .videoToGIF: return "Video to GIF"
        case .fitToSize: return "Fit to Size"
        case .qrMake: return "Make QR Code"
        case .qrRead: return "Read QR & Barcodes"
        case .checksum: return "Check File Fingerprint"
        }
    }

    var subtitle: String {
        switch self {
        case .screenshotLibrary: return "Every screenshot, named for what’s in it and searchable by its text."
        case .markup: return "Arrows, boxes, highlights, text — and hide private info automatically."
        case .screenshotFrame: return "Put a screenshot on a colour background with space and soft corners, ready to post."
        case .copyText: return "Grab the text from any screenshot, photo or scan."
        case .cleanDesktop: return "Move screenshots off your Desktop into tidy monthly folders."
        case .imageCompress: return "Make photos smaller for email, uploads and storage."
        case .imageConvert: return "HEIC, AVIF, PNG, JPEG, TIFF, GIF, BMP — in any direction."
        case .imageResize: return "Resize to a size or percentage, optionally crop to a ratio."
        case .imageCrop: return "Drag to crop one image precisely."
        case .imageRotate: return "Turn images the right way up, or mirror them."
        case .blurFaces: return "Find every face and hide it before you share a photo."
        case .imageWatermark: return "Put your name or © on many images at once."
        case .imagesToGIF: return "Play images one after another as a looping GIF."
        case .imageJoin: return "Put images side by side, or stack screenshots into one long picture."
        case .pdfOrganize: return "See every page. Move, turn or delete pages."
        case .pdfSign: return "Draw or type your signature and put it on the page."
        case .pdfRedact: return "Black out names, numbers and other private words for good."
        case .batchRename: return "Give many files new names at once. You can undo it."
        case .findDuplicates: return "Find files that are exactly the same, and move the extra copies to the Bin."
        case .removeBackground: return "Cut out the person, pet or object. You get a see-through PNG."
        case .removePhotoInfo: return "Remove where and when a photo was taken before you share it. No quality loss."
        case .pdfMerge: return "Combine PDFs and images into one PDF, in your order."
        case .imagesToPDF: return "Turn photos or scans into a single PDF."
        case .pdfSplit: return "Split into pages, chunks or custom ranges."
        case .pdfCompress: return "Shrink PDFs to fit upload limits."
        case .pdfToImages: return "Save every page as PNG or JPEG."
        case .videoCompress: return "Re-encode videos with the Mac’s hardware encoder."
        case .extractAudio: return "Save the sound of a video as an .m4a file."
        case .downloadVideo: return "Paste a YouTube link and save the video or its sound to your Mac."
        case .transcribe: return "Turn what people say in a recording or video into text. Works without the internet."
        case .zip: return "Bundle files and folders into a .zip."
        case .unzip: return "Open zip, 7z, rar, tar.gz and more."
        case .splitFile: return "Cut a huge file into parts (.001, .002…)."
        case .joinFiles: return "Rebuild a file from its .001, .002… parts."
        case .pdfToText: return "Save all the text in a PDF as a text file — scans too."
        case .pdfStamp: return "Add “DRAFT”, your name, or page numbers to every page."
        case .pdfRotate: return "Turn sideways or upside-down pages the right way."
        case .pdfProtect: return "Add a password so only people you trust can open it."
        case .pdfUnlock: return "Remove a password you know, plus copy and print limits."
        case .trimMedia: return "Keep just the part you need. Videos are cut without losing quality."
        case .videoToGIF: return "Turn a short clip into a looping GIF."
        case .fitToSize: return "Make an image, PDF or video smaller than a size you pick, like 100 KB or 25 MB."
        case .qrMake: return "For a link, some text or your Wi-Fi. Put it on a slide or a poster."
        case .qrRead: return "Find the link or text inside a QR code or barcode."
        case .checksum: return "SHA-256 and MD5, to prove a download or copy is identical."
        }
    }

    var symbol: String {
        switch self {
        case .screenshotLibrary: return "photo.on.rectangle.angled"
        case .markup: return "pencil.tip.crop.circle"
        case .screenshotFrame: return "rectangle.inset.filled"
        case .copyText: return "text.viewfinder"
        case .cleanDesktop: return "sparkles"
        case .imageCompress: return "arrow.down.right.and.arrow.up.left"
        case .imageConvert: return "arrow.triangle.2.circlepath"
        case .imageResize: return "arrow.up.left.and.arrow.down.right"
        case .imageCrop: return "crop"
        case .imageRotate: return "rotate.right"
        case .blurFaces: return "face.dashed"
        case .imageWatermark: return "signature"
        case .imagesToGIF: return "photo.stack"
        case .imageJoin: return "rectangle.split.2x1"
        case .pdfOrganize: return "square.grid.2x2"
        case .pdfSign: return "pencil.and.scribble"
        case .pdfRedact: return "eye.slash"
        case .batchRename: return "character.cursor.ibeam"
        case .findDuplicates: return "square.on.square"
        case .removeBackground: return "person.and.background.dotted"
        case .removePhotoInfo: return "location.slash"
        case .pdfMerge: return "doc.on.doc"
        case .imagesToPDF: return "photo.on.rectangle"
        case .pdfSplit: return "square.split.1x2"
        case .pdfCompress: return "doc.zipper"
        case .pdfToImages: return "photo.stack"
        case .videoCompress: return "film"
        case .extractAudio: return "waveform"
        case .transcribe: return "captions.bubble"
        case .downloadVideo: return "arrow.down.circle"
        case .zip: return "archivebox"
        case .unzip: return "shippingbox"
        case .splitFile: return "square.split.2x1"
        case .joinFiles: return "link"
        case .pdfToText: return "doc.plaintext"
        case .pdfStamp: return "number.square"
        case .pdfRotate: return "rotate.right"
        case .pdfProtect: return "lock"
        case .pdfUnlock: return "lock.open"
        case .trimMedia: return "scissors"
        case .videoToGIF: return "film.stack"
        case .fitToSize: return "scalemass"
        case .qrMake: return "qrcode"
        case .qrRead: return "qrcode.viewfinder"
        case .checksum: return "checkmark.seal"
        }
    }

    var keywords: [String] {
        switch self {
        case .screenshotLibrary: return ["screenshot", "capture", "search", "rename", "organize", "find"]
        case .screenshotFrame: return ["frame", "background", "gradient", "beautify", "mockup", "post", "share", "padding"]
        case .markup: return ["annotate", "arrow", "redact", "blur", "hide", "privacy", "highlight", "screenshot"]
        case .copyText: return ["ocr", "text", "recognize", "scan", "copy", "extract"]
        case .cleanDesktop: return ["tidy", "organize", "desktop", "screenshots", "move", "clutter"]
        case .imageCompress: return ["shrink", "reduce", "optimize", "photo", "jpg", "smaller"]
        case .imageConvert: return ["heic", "avif", "png", "jpg", "jpeg", "format", "change", "photo"]
        case .imageResize: return ["scale", "dimensions", "pixels", "photo", "instagram"]
        case .imageCrop: return ["cut", "trim", "photo", "square"]
        case .imageRotate: return ["turn", "flip", "mirror", "upside down", "sideways", "orientation"]
        case .blurFaces: return ["face", "pixelate", "hide", "privacy", "anonymous", "censor", "blur"]
        case .imageWatermark: return ["copyright", "name", "logo", "stamp", "brand", "text", "©"]
        case .imagesToGIF: return ["animation", "slideshow", "animated", "frames", "loop"]
        case .imageJoin: return ["combine", "merge", "stitch", "collage", "side by side", "long screenshot", "stack"]
        case .pdfOrganize: return ["reorder", "pages", "delete", "remove", "move", "order", "arrange", "sort"]
        case .pdfSign: return ["signature", "contract", "form", "initials", "write", "agree"]
        case .pdfRedact: return ["black out", "hide", "censor", "privacy", "private", "cover", "remove words"]
        case .batchRename: return ["names", "number", "replace", "many files", "date", "prefix"]
        case .findDuplicates: return ["same", "copies", "clean", "space", "double", "twice", "storage"]
        case .removeBackground: return ["background", "cut out", "transparent", "subject", "sticker", "png"]
        case .removePhotoInfo: return ["metadata", "exif", "gps", "location", "privacy", "strip", "camera", "date"]
        case .pdfMerge: return ["combine", "join", "append"]
        case .imagesToPDF: return ["scan", "photo", "convert", "jpg to pdf"]
        case .pdfSplit: return ["pages", "extract", "separate", "cut"]
        case .pdfCompress: return ["shrink", "reduce", "smaller", "upload"]
        case .pdfToImages: return ["png", "jpg", "export", "pages", "convert"]
        case .videoCompress: return ["mp4", "mov", "shrink", "convert", "hevc", "h264"]
        case .extractAudio: return ["sound", "m4a", "music", "mp3"]
        case .downloadVideo: return ["youtube", "download", "save", "link", "url", "offline", "mp4", "music", "vimeo"]
        case .transcribe: return ["transcript", "speech", "text", "subtitles", "captions", "voice", "dictation", "meeting", "podcast", "lecture"]
        case .zip: return ["compress", "archive", "bundle"]
        case .unzip: return ["extract", "decompress", "rar", "7z", "archive"]
        case .splitFile: return ["chunk", "parts", "large", "email", "usb"]
        case .joinFiles: return ["merge", "parts", "combine", "001"]
        case .pdfToText: return ["ocr", "extract", "copy", "scan", "txt", "words", "text"]
        case .pdfStamp: return ["watermark", "stamp", "page numbers", "draft", "confidential", "label"]
        case .pdfRotate: return ["turn", "orientation", "landscape", "upside down", "sideways"]
        case .pdfProtect: return ["password", "encrypt", "protect", "secure", "lock"]
        case .pdfUnlock: return ["password", "decrypt", "remove", "restrictions", "unlock"]
        case .trimMedia: return ["cut", "clip", "shorten", "start", "end", "mp3", "recording", "audio"]
        case .videoToGIF: return ["gif", "animation", "meme", "loop", "clip"]
        case .fitToSize: return ["limit", "upload", "email", "moodle", "canvas", "kb", "mb", "smaller", "under", "shrink", "compress"]
        case .qrMake: return ["qr", "link", "wifi", "share", "generate", "code"]
        case .qrRead: return ["scan", "qr", "barcode", "decode", "link"]
        case .checksum: return ["checksum", "hash", "sha256", "md5", "verify", "integrity"]
        }
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        return title.lowercased().contains(q) || subtitle.lowercased().contains(q)
            || category.title.lowercased().contains(q) || keywords.contains { $0.contains(q) }
    }

    /// Tools whose job is making files smaller (their savings count towards "Space saved").
    /// False for tools whose result is text on screen (no new files), so "Save to" is hidden.
    var makesFiles: Bool {
        switch self {
        case .qrRead, .checksum, .copyText: return false
        default: return true
        }
    }

    var reducesSize: Bool {
        switch self {
        case .imageCompress, .imageResize, .pdfCompress, .videoCompress, .fitToSize: return true
        default: return false
        }
    }

    /// Shown on Home and in the command palette before anything is typed.
    static let popular: [ToolID] = [.fitToSize, .imageCompress, .pdfMerge, .pdfCompress, .imageConvert, .copyText]

    /// Tools that work on files you drop in (the home screen suggests only these).
    var acceptsDroppedFiles: Bool {
        self != .screenshotLibrary && self != .cleanDesktop && self != .qrMake && self != .downloadVideo
    }

    var inputPolicy: InputPolicy {
        switch self {
        case .screenshotLibrary, .cleanDesktop:
            return InputPolicy(types: [.image], hint: "Drop screenshots")
        case .qrMake, .downloadVideo:
            return InputPolicy(types: [], hint: "")
        case .qrRead:
            return InputPolicy(types: [.image], hint: "Drop images or screenshots with a QR code or barcode")
        case .checksum:
            return InputPolicy(types: [.item], hint: "Drop any files")
        case .fitToSize:
            return InputPolicy(types: [.image, .pdf, .movie], extensions: MediaTools.videoExtensions,
                               hint: "Drop images, PDFs or videos")
        case .pdfToText, .pdfStamp, .pdfRotate, .pdfProtect, .pdfUnlock:
            return InputPolicy(types: [.pdf], hint: "Drop PDF files")
        case .videoToGIF:
            return InputPolicy(types: [.movie], extensions: MediaTools.videoExtensions, hint: "Drop videos (MOV, MP4, M4V)")
        case .trimMedia:
            return InputPolicy(types: [.audiovisualContent], hint: "Drop videos or audio files")
        case .markup:
            return InputPolicy(types: [.image], allowsMultiple: false, hint: "Drop a screenshot or image")
        case .screenshotFrame:
            return InputPolicy(types: [.image], hint: "Drop screenshots")
        case .removeBackground, .removePhotoInfo, .blurFaces, .imageWatermark, .imageRotate:
            return InputPolicy(types: [.image], hint: "Drop photos or folders of photos")
        case .imageJoin:
            return InputPolicy(types: [.image], isOrdered: true, hint: "Drop two or more images, then put them in order")
        case .pdfOrganize, .pdfSign, .pdfRedact:
            return InputPolicy(types: [.pdf], allowsMultiple: false, expandsFolders: false, hint: "Drop one PDF file")
        case .batchRename:
            return InputPolicy(types: [.item], hint: "Drop files, or a folder to rename the files in it")
        case .findDuplicates:
            return InputPolicy(types: [.item], acceptsFolders: true, expandsFolders: false, hint: "Drop a folder, like Downloads")
        case .imagesToGIF:
            return InputPolicy(types: [.image], isOrdered: true, hint: "Drop two or more images, then put them in order")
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
        case .transcribe:
            return InputPolicy(types: [.audiovisualContent], hint: "Drop recordings or videos with people talking")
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
