import OneToolKit
import SwiftUI

enum AspectChoice: String, CaseIterable, Identifiable {
    case free, original, square, r4x3, r3x2, r16x9, r9x16, r4x5

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: return "Free"
        case .original: return "Original"
        case .square: return "Square 1:1"
        case .r4x3: return "4:3"
        case .r3x2: return "3:2"
        case .r16x9: return "16:9 (widescreen)"
        case .r9x16: return "9:16 (stories)"
        case .r4x5: return "4:5 (portrait post)"
        }
    }

    var ratio: (Double, Double)? {
        switch self {
        case .free, .original: return nil
        case .square: return (1, 1)
        case .r4x3: return (4, 3)
        case .r3x2: return (3, 2)
        case .r16x9: return (16, 9)
        case .r9x16: return (9, 16)
        case .r4x5: return (4, 5)
        }
    }
}

struct ImageToolView: View {
    enum Mode { case compress, convert, resize }
    enum ResizeBy: String, CaseIterable, Identifiable {
        case longestSide = "Longest side", percentage = "Percentage"
        var id: String { rawValue }
    }

    let mode: Mode
    @StateObject private var model: FileJobModel
    @State private var format: ImageFormat?
    @State private var quality: Double
    @State private var maxSize = 0
    @State private var resizeBy: ResizeBy = .longestSide
    @State private var longestSide = 1920
    @State private var percentage = 50.0
    @State private var aspect: AspectChoice = .original
    @State private var keepMetadata = false
    @State private var onlyIfSmaller = true

    init(mode: Mode) {
        self.mode = mode
        let tool: ToolID = mode == .compress ? .imageCompress : (mode == .convert ? .imageConvert : .imageResize)
        _model = StateObject(wrappedValue: FileJobModel(policy: tool.inputPolicy))
        _quality = State(initialValue: mode == .compress ? 0.7 : 0.85)
        _format = State(initialValue: mode == .convert ? .jpeg : nil)
    }

    private var tool: ToolID {
        switch mode {
        case .compress: return .imageCompress
        case .convert: return .imageConvert
        case .resize: return .imageResize
        }
    }

    private var showsQuality: Bool {
        guard let format else { return true } // "keep original" may be JPEG/HEIC
        return format.isLossy
    }

    var body: some View {
        ToolScaffold(tool: tool, model: model, actionTitle: actionTitle) {
            switch mode {
            case .compress: compressOptions
            case .convert: convertOptions
            case .resize: resizeOptions
            }
        } run: {
            run()
        }
    }

    private var actionTitle: String {
        switch mode {
        case .compress: return "Compress"
        case .convert: return "Convert"
        case .resize: return "Resize"
        }
    }

    @ViewBuilder private var compressOptions: some View {
        qualitySlider
        Picker("Format", selection: $format) {
            Text("Keep original").tag(ImageFormat?.none)
            ForEach(ImageFormat.writable.filter(\.isLossy)) { Text($0.displayName).tag(ImageFormat?.some($0)) }
        }
        .fixedSize()
        .tint(Theme.ink) // menu text in ink, not the accent green
        Picker("Max size", selection: $maxSize) {
            Text("Keep dimensions").tag(0)
            Text("3840 px (4K)").tag(3840)
            Text("2560 px").tag(2560)
            Text("1920 px (Full HD)").tag(1920)
            Text("1280 px").tag(1280)
            Text("1024 px").tag(1024)
        }
        .fixedSize()
        .tint(Theme.ink) // menu text in ink, not the accent green
        metadataToggle
        Toggle("Skip images that wouldn’t get smaller", isOn: $onlyIfSmaller)
        Text("Tip: PNG is lossless, so the quality slider doesn’t change it. To shrink PNGs, lower the max size or choose HEIC/JPEG.")
            .font(.callout)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder private var convertOptions: some View {
        Picker("Convert to", selection: $format) {
            ForEach(ImageFormat.writable) { Text($0.displayName).tag(ImageFormat?.some($0)) }
        }
        .pickerStyle(.segmented)
        if showsQuality { qualitySlider }
        metadataToggle
        if format?.supportsTransparency == false {
            Text("\(format?.displayName ?? "") has no transparency: see-through areas become white.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var resizeOptions: some View {
        Picker("Resize by", selection: $resizeBy) {
            ForEach(ResizeBy.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .fixedSize()
        if resizeBy == .longestSide {
            HStack {
                Text("Longest side")
                TextField("Pixels", value: $longestSide, format: .number)
                    .frame(width: 90)
                    .textFieldStyle(.roundedBorder)
                Text("px")
                Spacer()
            }
        } else {
            HStack {
                Text("Scale")
                Slider(value: $percentage, in: 5...100, step: 5)
                Text("\(Int(percentage))%").monospacedDigit().frame(width: 44, alignment: .trailing)
            }
        }
        Picker("Crop to", selection: $aspect) {
            ForEach(AspectChoice.allCases.filter { $0 != .free }) { Text($0.title).tag($0) }
        }
        .fixedSize()
        .tint(Theme.ink) // menu text in ink, not the accent green
        qualitySlider
        metadataToggle
        Text("Images are never enlarged, only made smaller.")
            .font(.callout)
            .foregroundStyle(.secondary)
    }

    private var qualitySlider: some View {
        HStack {
            Text("Quality")
            Slider(value: $quality, in: 0.1...1, step: 0.05) {
                EmptyView()
            } minimumValueLabel: {
                Text("Smaller").font(.caption)
            } maximumValueLabel: {
                Text("Better").font(.caption)
            }
            Text("\(Int((quality * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
        }
    }

    private var metadataToggle: some View {
        Toggle("Keep photo info (date, camera, location)", isOn: $keepMetadata)
            .help("Off by default, so you don’t accidentally share where a photo was taken.")
    }

    private func makeOptions() -> ImageOptions {
        var options = ImageOptions(format: format, quality: quality, preserveMetadata: keepMetadata)
        switch mode {
        case .compress:
            options.maxPixelSize = maxSize > 0 ? maxSize : nil
            options.onlyKeepIfSmaller = onlyIfSmaller
            options.outputSuffix = "compressed"
        case .convert:
            options.outputSuffix = nil
        case .resize:
            if resizeBy == .longestSide {
                options.maxPixelSize = max(1, longestSide)
            } else {
                options.scale = percentage / 100
            }
            if case let (w, h)? = aspect.ratio { options.crop = .aspectRatio(width: w, height: h) }
            options.outputSuffix = "resized"
        }
        return options
    }

    private func run() {
        let options = makeOptions()
        model.runEach(concurrency: 4) { url, folder, _ in
            let result = try ImageProcessor.process(url, options: options, outputFolder: folder)
            guard let output = result.output else {
                return JobOutput(files: [], detail: "Already as small as it gets — original kept")
            }
            let size = FileInfo.comparison(from: result.inputBytes, to: result.outputBytes)
            return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(result.pixelWidth)×\(result.pixelHeight) · \(size)")
        }
    }
}

// MARK: - Crop

struct ImageCropView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.imageCrop.inputPolicy)
    @State private var preview: NSImage?
    @State private var pixelSize: CGSize = .zero
    @State private var rect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @State private var aspect: AspectChoice = .free
    @State private var keepMetadata = false

    private var lockedRatio: Double? {
        guard pixelSize.width > 0, pixelSize.height > 0 else { return nil }
        if aspect == .original { return 1 }
        guard case let (w, h)? = aspect.ratio else { return nil }
        // Ratio in normalized (0…1) units.
        return (w / h) * (pixelSize.height / pixelSize.width)
    }

    var body: some View {
        ToolScaffold(tool: .imageCrop, model: model, actionTitle: "Crop", canRun: preview != nil) {
            if let preview {
                CropEditor(image: preview, pixelSize: pixelSize, rect: $rect, lockedRatio: lockedRatio)
                    .frame(height: 400)
                    .frame(maxWidth: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
            HStack {
                Picker("Aspect ratio", selection: $aspect) {
                    ForEach(AspectChoice.allCases) { Text($0.title).tag($0) }
                }
                .fixedSize()
                .tint(Theme.ink) // menu text in ink, not the accent green
                Spacer()
                Text("\(Int((rect.width * pixelSize.width).rounded())) × \(Int((rect.height * pixelSize.height).rounded())) px")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Reset") { resetRect() }
            }
            Toggle("Keep photo info (date, camera, location)", isOn: $keepMetadata)
        } run: {
            let options = ImageOptions(quality: 0.92, crop: .normalizedRect(rect), preserveMetadata: keepMetadata, outputSuffix: "cropped")
            model.runEach { url, folder, _ in
                let result = try ImageProcessor.process(url, options: options, outputFolder: folder)
                guard let output = result.output else { throw ToolError.writeFailed(url.lastPathComponent) }
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(result.pixelWidth)×\(result.pixelHeight)")
            }
        }
        .onChange(of: model.inputs, initial: true) { loadPreview() }
        .onChange(of: aspect) { resetRect() }
    }

    private func loadPreview() {
        guard let url = model.inputs.first else {
            preview = nil
            return
        }
        Task {
            let loaded = await Task.detached(priority: .userInitiated) { () -> LoadedPreview? in
                guard let image = ImageProcessor.previewImage(at: url, maxPixelSize: 1600),
                      let size = ImageProcessor.uprightPixelSize(of: url) else { return nil }
                return LoadedPreview(image: image, size: size)
            }.value
            guard let cgImage = loaded?.image, let size = loaded?.size else { return }
            pixelSize = size
            preview = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            resetRect()
        }
    }

    private func resetRect() {
        guard pixelSize.width > 0 else { return }
        if case let (w, h)? = aspect.ratio,
           let pixels = ImageProcessor.cropRect(for: .aspectRatio(width: w, height: h), imageSize: pixelSize) {
            rect = CGRect(x: pixels.minX / pixelSize.width, y: pixels.minY / pixelSize.height,
                          width: pixels.width / pixelSize.width, height: pixels.height / pixelSize.height)
        } else {
            rect = CGRect(x: 0, y: 0, width: 1, height: 1)
        }
    }
}

private struct LoadedPreview: @unchecked Sendable {
    let image: CGImage
    let size: CGSize
}

/// Image with a draggable crop rectangle. `rect` is normalized (0…1), origin top-left.
struct CropEditor: View {
    enum Corner: CaseIterable, Identifiable {
        case topLeft, topRight, bottomLeft, bottomRight
        var id: Self { self }
        var movesLeft: Bool { self == .topLeft || self == .bottomLeft }
        var movesTop: Bool { self == .topLeft || self == .topRight }
        func point(in rect: CGRect) -> CGPoint {
            CGPoint(x: movesLeft ? rect.minX : rect.maxX, y: movesTop ? rect.minY : rect.maxY)
        }
    }

    let image: NSImage
    let pixelSize: CGSize
    @Binding var rect: CGRect
    let lockedRatio: Double?
    @State private var dragStart: CGRect?

    private let minimumSize = 0.04

    var body: some View {
        GeometryReader { geometry in
            let fitted = fittedSize(in: geometry.size)
            let frame = CGRect(x: rect.minX * fitted.width, y: rect.minY * fitted.height,
                               width: rect.width * fitted.width, height: rect.height * fitted.height)
            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: fitted.width, height: fitted.height)

                Path { path in
                    path.addRect(CGRect(origin: .zero, size: fitted))
                    path.addRect(frame)
                }
                .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                ThirdsGrid()
                    .stroke(Color.white.opacity(0.45), lineWidth: 0.5)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .allowsHitTesting(false)

                Rectangle()
                    .fill(Color.white.opacity(0.001))
                    .overlay(Rectangle().strokeBorder(Color.white, lineWidth: 2))
                    .frame(width: frame.width, height: frame.height)
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { move(by: $0.translation, in: fitted) }
                            .onEnded { _ in dragStart = nil }
                    )
                    .position(x: frame.midX, y: frame.midY)
                    .accessibilityLabel("Crop area")

                ForEach(Corner.allCases) { corner in
                    Circle()
                        .fill(Color.white)
                        .shadow(radius: 2)
                        .frame(width: 16, height: 16)
                        .padding(6)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 1)
                                .onChanged { resize(corner, by: $0.translation, in: fitted) }
                                .onEnded { _ in dragStart = nil }
                        )
                        .position(corner.point(in: frame))
                }
            }
            .frame(width: fitted.width, height: fitted.height)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        guard pixelSize.width > 0, pixelSize.height > 0, available.width > 0, available.height > 0 else { return .zero }
        let scale = min(available.width / pixelSize.width, available.height / pixelSize.height)
        return CGSize(width: pixelSize.width * scale, height: pixelSize.height * scale)
    }

    private func move(by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        if dragStart == nil { dragStart = rect }
        guard let start = dragStart else { return }
        var moved = start.offsetBy(dx: translation.width / size.width, dy: translation.height / size.height)
        moved.origin.x = min(max(0, moved.minX), 1 - moved.width)
        moved.origin.y = min(max(0, moved.minY), 1 - moved.height)
        rect = moved
    }

    private func resize(_ corner: Corner, by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        if dragStart == nil { dragStart = rect }
        guard let start = dragStart else { return }
        let dx = translation.width / size.width
        let dy = translation.height / size.height
        var minX = start.minX, maxX = start.maxX, minY = start.minY, maxY = start.maxY

        if corner.movesLeft { minX = min(max(0, minX + dx), maxX - minimumSize) } else { maxX = max(min(1, maxX + dx), minX + minimumSize) }
        if corner.movesTop { minY = min(max(0, minY + dy), maxY - minimumSize) } else { maxY = max(min(1, maxY + dy), minY + minimumSize) }

        if let ratio = lockedRatio, ratio > 0 {
            var width = maxX - minX
            var height = width / ratio
            let available = corner.movesTop ? maxY : 1 - minY
            if height > available {
                height = available
                width = height * ratio
            }
            if corner.movesLeft { minX = maxX - width } else { maxX = minX + width }
            if corner.movesTop { minY = maxY - height } else { maxY = minY + height }
        }
        rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

private struct ThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for i in 1...2 {
            let x = rect.minX + rect.width * CGFloat(i) / 3
            let y = rect.minY + rect.height * CGFloat(i) / 3
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
