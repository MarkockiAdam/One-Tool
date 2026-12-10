import AppKit
import OneToolKit
import SwiftUI

/// What the Drop Shelf shows: drop → pick → drag the result out.
struct DropShelfView: View {
    @ObservedObject var controller: DropShelfController
    @ObservedObject var model: FileJobModel
    @State private var isTargeted = false

    private var files: [URL] { model.inputs }
    private var actions: [QuickAction] { Array(QuickAction.suggestions(for: files).prefix(4)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            header
            if files.isEmpty {
                emptyWell
            } else if model.isRunning {
                running
            } else if !model.results.isEmpty {
                done
            } else {
                choose
            }
        }
        .padding(14)
        .frame(width: 300)
        // Paper on top of the glass: the shelf floats over any wallpaper, so its text needs a calm, solid backing.
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.canvas.opacity(0.94)))
        .glassSurface(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            FileDrop.load(providers) { urls in
                guard !urls.isEmpty, !model.isRunning else { return }
                controller.startOver()
                controller.keep()
                model.add(urls)
            }
            return true
        }
        .onChange(of: model.isRunning) { _, running in
            if !running { controller.finished() }
        }
        .animation(.easeOut(duration: 0.2), value: files)
        .animation(.easeOut(duration: 0.2), value: model.results.count)
    }

    // MARK: Pieces

    private var header: some View {
        HStack(spacing: Theme.Space.s) {
            AppMark(size: 18)
            Text("Drop Shelf")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Spacer()
            Button { controller.hide() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .buttonStyle(.plain)
            .help("Close")
            .accessibilityLabel("Close the Drop Shelf")
        }
    }

    private var emptyWell: some View {
        DropWell(isTargeted: isTargeted, cornerRadius: Theme.Radius.tile, onChoose: { model.chooseFiles() }) {
            VStack(spacing: Theme.Space.s) {
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(isTargeted ? Theme.highlight : Theme.secondaryInk)
                Text("Drop files here")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text("Then pick what you want")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
            }
            .frame(maxWidth: .infinity, minHeight: 150)
        }
    }

    private var fileStrip: some View {
        HStack(spacing: Theme.Space.s) {
            HStack(spacing: -14) {
                ForEach(Array(files.prefix(3).enumerated()), id: \.element) { index, url in
                    FileThumbnail(url: url, side: 36).zIndex(Double(3 - index))
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(files.count == 1 ? files[0].lastPathComponent : "\(files.count) files")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(FileInfo.formatted(model.totalInputBytes))
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondaryInk)
            }
            Spacer(minLength: 0)
        }
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            fileStrip
            Hairline()
            Text(actions.isEmpty ? "One Tool can’t do anything with these yet." : "Pick what you want")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryInk)
            VStack(spacing: 2) {
                ForEach(actions) { action in
                    ShelfActionRow(action: action) { controller.run(action) }
                }
            }
            Hairline()
            HStack {
                Button("Open in One Tool") { controller.openFilesInApp() }
                    .buttonStyle(TextLinkStyle())
                Spacer()
                ShelfFileButtons(files: files)
                Button("Start Over") { controller.startOver() }
                    .buttonStyle(TextLinkStyle())
                    .foregroundStyle(Theme.secondaryInk)
            }
            .font(.system(size: 12))
        }
    }

    private var running: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            fileStrip
            Text(controller.activeAction?.title ?? "Working")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.ink)
            ProgressView(value: model.progress)
            Button("Stop") { model.cancel() }
                .buttonStyle(TextLinkStyle())
                .font(.system(size: 12))
        }
    }

    private var done: some View {
        let outputs = model.allOutputFiles
        let failed = model.results.filter(\.isError)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: failed.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(failed.isEmpty ? Theme.highlight : Theme.warning)
                VStack(alignment: .leading, spacing: 1) {
                    Text(failed.isEmpty ? "Done" : "Something went wrong")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(outputs.isEmpty ? (failed.first?.detail ?? "") : "Drag \(outputs.count == 1 ? "it" : "them") anywhere: Mail, Messages, a folder.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryInk)
                        .lineLimit(2)
                }
            }
            if !outputs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Theme.Space.s) {
                        ForEach(outputs, id: \.self) { url in
                            VStack(spacing: 3) {
                                FileThumbnail(url: url, side: 64)
                                Text(FileInfo.formatted(FileInfo.size(of: url)))
                                    .font(.system(size: 10))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondaryInk)
                            }
                            .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                            .help("Drag to share. \(url.lastPathComponent)")
                        }
                    }
                }
            }
            if let notice = controller.clipboardNotice {
                Label(notice, systemImage: "doc.on.clipboard")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.highlight)
            }
            HStack {
                if !outputs.isEmpty {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(outputs) }
                        .buttonStyle(QuietButtonStyle())
                    ShelfFileButtons(files: outputs)
                }
                Spacer()
                Button("Start Over") { controller.startOver() }
                    .buttonStyle(TextLinkStyle())
                    .font(.system(size: 12))
            }
        }
    }
}

/// Send with AirDrop, or copy the full paths (one per line). Works for any file, even ones no tool can open.
private struct ShelfFileButtons: View {
    let files: [URL]
    @State private var copied = false

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Button {
                NSSharingService(named: .sendViaAirDrop)?.perform(withItems: files)
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            .help("Send with AirDrop")
            .accessibilityLabel("Send with AirDrop")
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(files.map(\.path).joined(separator: "\n"), forType: .string)
                copied = true
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
            }
            .help(copied ? "Path copied" : "Copy path")
            .accessibilityLabel(copied ? "Path copied" : "Copy path")
        }
        .buttonStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(Theme.secondaryInk)
        .onChange(of: files) { copied = false }
    }
}

private struct ShelfActionRow: View {
    let action: QuickAction
    let run: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: run) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: action.symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text(action.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Text(action.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.secondaryInk)
                    .opacity(isHovered ? 1 : 0)
            }
            .padding(.horizontal, Theme.Space.s)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(isHovered ? Theme.surface : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("\(action.title). \(action.subtitle)")
    }
}

// MARK: - Quick Wheel

/// Opens under the mouse when you hold Shift while dragging files. Drop on a choice and it runs straight away.
struct QuickWheelView: View {
    static let size: CGFloat = 340

    let actions: [QuickAction]
    let drop: (QuickAction, [URL]) -> Void

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.canvas.opacity(0.94))
                .glassSurface(in: Circle())
                .overlay(Circle().strokeBorder(Theme.hairline))
            Text("Drop on\na choice")
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryInk)
                .allowsHitTesting(false)
            ForEach(Array(actions.enumerated()), id: \.element) { index, action in
                let angle = Double(index) / Double(actions.count) * 2 * .pi - .pi / 2
                WheelChoice(action: action) { urls in drop(action, urls) }
                    .position(x: Self.size / 2 + cos(angle) * 112, y: Self.size / 2 + sin(angle) * 112)
            }
        }
        .frame(width: Self.size, height: Self.size)
    }
}

private struct WheelChoice: View {
    let action: QuickAction
    let drop: ([URL]) -> Void
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: action.symbol)
                .font(.system(size: 18))
            Text(action.title)
                .font(.system(size: 11, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .foregroundStyle(isTargeted ? Theme.onControl : Theme.ink)
        .frame(width: 92, height: 64)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(isTargeted ? Theme.control : Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile).strokeBorder(Theme.hairline))
        .scaleEffect(isTargeted ? 1.08 : 1)
        .animation(.easeOut(duration: 0.12), value: isTargeted)
        .overlay(FileDropArea(isTargeted: $isTargeted) { urls in drop(urls) })
        .accessibilityLabel(action.title)
    }
}

/// A drop area built on AppKit. SwiftUI's `onDrop` makes One Tool the active app, which pulls the main window
/// to the front. A plain AppKit drop doesn't, so the Quick Wheel stays out of the way.
private struct FileDropArea: NSViewRepresentable {
    @Binding var isTargeted: Bool
    let drop: ([URL]) -> Void

    func makeNSView(context: Context) -> DropView {
        let view = DropView()
        view.registerForDraggedTypes([.fileURL])
        return view
    }

    func updateNSView(_ view: DropView, context: Context) {
        view.target = { isTargeted = $0 }
        view.drop = drop
    }

    final class DropView: NSView {
        var target: (Bool) -> Void = { _ in }
        var drop: ([URL]) -> Void = { _ in }

        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            target(true)
            return .copy
        }

        override func draggingExited(_ sender: NSDraggingInfo?) { target(false) }

        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            target(false)
            let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                              options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
            guard !urls.isEmpty else { return false }
            drop(urls)
            return true
        }
    }
}
