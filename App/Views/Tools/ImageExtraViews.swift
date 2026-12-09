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
