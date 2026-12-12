import AppKit
import OneToolKit
import SwiftUI

// MARK: - Remove Background

struct RemoveBackgroundView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.removeBackground.inputPolicy)

    var body: some View {
        ToolScaffold(tool: .removeBackground, model: model, actionTitle: "Remove Background") {
            Text("Works best on photos with one clear person, pet or object. Everything else becomes see-through.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            model.runEach(concurrency: 2) { url, folder, _ in
                let output = try BackgroundRemover.removeBackground(url, outputFolder: folder)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · see-through PNG")
            }
        }
    }
}

// MARK: - Remove Location & Info

struct RemovePhotoInfoView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.removePhotoInfo.inputPolicy)
    @State private var mode: PhotoInfoRemover.Mode = .everything

    var body: some View {
        ToolScaffold(tool: .removePhotoInfo, model: model, actionTitle: "Remove Info") {
            Picker("Remove", selection: $mode) {
                ForEach(PhotoInfoRemover.Mode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text(mode == .everything
                 ? "Removes the location, camera, date and any other hidden info. The photo itself looks exactly the same."
                 : "Removes only where the photo was taken. The date and camera stay.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let mode = mode
            model.runEach(concurrency: 4) { url, folder, _ in
                let found = PhotoInfoRemover.info(in: url)
                let output = try PhotoInfoRemover.clean(url, mode: mode, outputFolder: folder)
                let removed = mode == .locationOnly ? (found.contains("location") ? ["location"] : []) : found
                return JobOutput(files: [output],
                                 detail: removed.isEmpty ? "\(output.lastPathComponent) · it had nothing to remove"
                                                         : "\(output.lastPathComponent) · removed \(removed.joined(separator: ", "))")
            }
        }
    }
}

// MARK: - Screenshot Background

struct ScreenshotFrameView: View {
    /// Background choices. These colour the picture you make, so they are not interface colours.
    enum Backdrop: String, CaseIterable, Identifiable {
        case sage, ocean, sunset, lilac, graphite, paper
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var colors: (RGBAColor, RGBAColor) {
            switch self {
            case .sage: return (RGBAColor(red: 0.53, green: 0.76, blue: 0.66), RGBAColor(red: 0.18, green: 0.25, blue: 0.22))
            case .ocean: return (RGBAColor(red: 0.36, green: 0.66, blue: 0.98), RGBAColor(red: 0.18, green: 0.24, blue: 0.62))
            case .sunset: return (RGBAColor(red: 1.0, green: 0.71, blue: 0.42), RGBAColor(red: 0.86, green: 0.29, blue: 0.45))
            case .lilac: return (RGBAColor(red: 0.85, green: 0.76, blue: 0.98), RGBAColor(red: 0.47, green: 0.36, blue: 0.80))
            case .graphite: return (RGBAColor(red: 0.33, green: 0.34, blue: 0.37), RGBAColor(red: 0.10, green: 0.10, blue: 0.12))
            case .paper: return (RGBAColor(red: 0.96, green: 0.95, blue: 0.92), RGBAColor(red: 0.96, green: 0.95, blue: 0.92))
            }
        }
    }

    enum Space: Double, CaseIterable, Identifiable {
        case small = 0.05, medium = 0.08, large = 0.12
        var id: Double { rawValue }
        var title: String {
            switch self {
            case .small: return "Small"
            case .medium: return "Medium"
            case .large: return "Large"
            }
        }
    }

    @StateObject private var model = FileJobModel(policy: ToolID.screenshotFrame.inputPolicy)
    @State private var backdrop: Backdrop = .sage
    @State private var space: Space = .medium
    @State private var roundCorners = true
    @State private var shadow = true
    @State private var preview: NSImage?

    private var style: FrameStyle {
        FrameStyle(start: backdrop.colors.0, end: backdrop.colors.1, padding: space.rawValue,
                   roundCorners: roundCorners, shadow: shadow)
    }

    var body: some View {
        ToolScaffold(tool: .screenshotFrame, model: model, actionTitle: "Add Background") {
            HStack(spacing: Theme.Space.s) {
                Text("Background")
                ForEach(Backdrop.allCases) { choice in
                    Button { backdrop = choice } label: {
                        Circle()
                            .fill(LinearGradient(colors: [Color(cgColor: choice.colors.0.cgColor), Color(cgColor: choice.colors.1.cgColor)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(Theme.hairline))
                            .padding(3)
                            .overlay(Circle().strokeBorder(backdrop == choice ? Theme.ink : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .help(choice.title)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(backdrop == choice ? .isSelected : [])
                }
            }
            Picker("Space around", selection: $space) {
                ForEach(Space.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            HStack(spacing: Theme.Space.l) {
                Toggle("Round corners", isOn: $roundCorners)
                Toggle("Shadow", isOn: $shadow)
            }
            if let preview {
                Image(nsImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 200)
                    .accessibilityLabel("Preview of the first screenshot")
            }
        } run: {
            let style = style
            model.runEach(concurrency: 4) { url, folder, _ in
                let output = try ScreenshotFramer.frame(url, style: style, outputFolder: folder)
                return JobOutput(files: [output], detail: output.lastPathComponent)
            }
        }
        .onChange(of: model.inputs.first) { updatePreview() }
        .onChange(of: style) { updatePreview() }
        .onAppear { updatePreview() }
    }

    private func updatePreview() {
        guard let url = model.inputs.first, let image = ImageProcessor.previewImage(at: url, maxPixelSize: 700),
              let framed = ScreenshotFramer.render(image, style: style) else { preview = nil; return }
        preview = NSImage(cgImage: framed, size: NSSize(width: framed.width, height: framed.height))
    }
}

// MARK: - Rotate & Flip

struct RotateImagesView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.imageRotate.inputPolicy)
    @State private var turn: ImageTurn = .right

    var body: some View {
        ToolScaffold(tool: .imageRotate, model: model, actionTitle: "Rotate") {
            Picker("Turn", selection: $turn) {
                ForEach(ImageTurn.allCases) { Text($0.title).tag($0) }
            }
            .fixedSize()
            .tint(Theme.ink)
            Text("Every image gets the same turn. Your originals stay as they are.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let turn = turn
            model.runEach(concurrency: 4) { url, folder, _ in
                let output = try ImageRotator.rotate(url, turn: turn, outputFolder: folder)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(turn.title.lowercased())")
            }
        }
    }
}

// MARK: - Blur Faces

struct BlurFacesView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.blurFaces.inputPolicy)

    var body: some View {
        ToolScaffold(tool: .blurFaces, model: model, actionTitle: "Blur Faces") {
            Text("One Tool finds every face and pixelates it. The location is removed too. To hide other things, use Mark Up & Redact.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            model.runEach(concurrency: 2) { url, folder, _ in
                let result = try FaceBlurrer.blurFaces(url, outputFolder: folder)
                return JobOutput(files: [result.output],
                                 detail: "\(result.output.lastPathComponent) · \(result.faces) face\(result.faces == 1 ? "" : "s") hidden")
            }
        }
    }
}

// MARK: - Watermark Images

struct WatermarkImagesView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.imageWatermark.inputPolicy)
    @AppStorage("watermarkText") private var text = ""
    @State private var place: WatermarkPlace = .bottomRight
    @State private var opacity = 0.6

    var body: some View {
        ToolScaffold(tool: .imageWatermark, model: model, actionTitle: "Add Watermark",
                     canRun: !text.trimmingCharacters(in: .whitespaces).isEmpty) {
            TextField("Words", text: $text, prompt: Text("For example: © Your Name"))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 320)
            Picker("Place", selection: $place) {
                ForEach(WatermarkPlace.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            HStack {
                Text("Strength")
                Slider(value: $opacity, in: 0.2...1)
                    .frame(maxWidth: 200)
                Text("\(Int(opacity * 100))%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } run: {
            let text = text, place = place, opacity = opacity
            model.runEach(concurrency: 4) { url, folder, _ in
                let output = try ImageWatermarker.watermark(url, text: text, place: place, opacity: opacity, outputFolder: folder)
                return JobOutput(files: [output], detail: output.lastPathComponent)
            }
        }
    }
}

// MARK: - Images to GIF

struct ImagesToGIFView: View {
    enum Speed: Double, CaseIterable, Identifiable {
        case fast = 0.25, medium = 0.6, slow = 1.5
        var id: Double { rawValue }
        var title: String {
            switch self {
            case .fast: return "Fast"
            case .medium: return "Medium"
            case .slow: return "Slow"
            }
        }
    }

    @StateObject private var model = FileJobModel(policy: ToolID.imagesToGIF.inputPolicy)
    @State private var speed: Speed = .medium
    @State private var size = 800

    var body: some View {
        ToolScaffold(tool: .imagesToGIF, model: model, actionTitle: "Make GIF", canRun: model.inputs.count >= 2) {
            Picker("Speed", selection: $speed) {
                ForEach(Speed.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("Size", selection: $size) {
                Text("Small (480 px)").tag(480)
                Text("Medium (800 px)").tag(800)
                Text("Large (1200 px)").tag(1200)
            }
            .fixedSize()
            .tint(Theme.ink)
            Text("The images play in the order of the list, then start again. Use the arrows to change the order.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let seconds = speed.rawValue, size = size
            model.runAll(title: "Animation.gif") { inputs, folder, _ in
                let directory = folder ?? inputs[0].deletingLastPathComponent()
                let output = OutputNaming.uniqueURL(in: directory, baseName: "Animation", pathExtension: "gif")
                try GIFMaker.makeGIF(inputs, secondsPerImage: seconds, maxSize: size, to: output)
                return JobOutput(files: [output], detail: "\(inputs.count) images · \(FileInfo.formatted(FileInfo.size(of: output)))")
            }
        }
    }
}

// MARK: - Join Images

struct JoinImagesView: View {
    enum Gap: Double, CaseIterable, Identifiable {
        case none = 0, small = 0.02, large = 0.06
        var id: Double { rawValue }
        var title: String {
            switch self {
            case .none: return "None"
            case .small: return "Small"
            case .large: return "Large"
            }
        }
    }

    @StateObject private var model = FileJobModel(policy: ToolID.imageJoin.inputPolicy)
    @State private var direction: ImageJoinDirection = .sideBySide
    @State private var gap: Gap = .none

    var body: some View {
        ToolScaffold(tool: .imageJoin, model: model, actionTitle: "Join Images", canRun: model.inputs.count >= 2) {
            Picker("Layout", selection: $direction) {
                ForEach(ImageJoinDirection.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("White space between", selection: $gap) {
                ForEach(Gap.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Text(direction == .sideBySide
                 ? "The images get the same height. The first one in the list goes on the left."
                 : "The images get the same width. The first one in the list goes on top. Good for long screenshots.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if model.inputs.count == 1 {
                Text("Add one more image to join.")
                    .font(.callout)
                    .foregroundStyle(Theme.warning)
            }
        } run: {
            let direction = direction, gap = gap.rawValue
            model.runAll(title: "Joined") { inputs, folder, _ in
                let output = try ImageJoiner.join(inputs, direction: direction, gap: gap, outputFolder: folder)
                return JobOutput(files: [output], detail: "\(inputs.count) images · \(FileInfo.formatted(FileInfo.size(of: output)))")
            }
        }
    }
}
