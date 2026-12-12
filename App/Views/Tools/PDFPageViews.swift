import AppKit
import OneToolKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

// Tools where you work on the pages themselves: Organize, Sign and Redact.

// MARK: - One big page

/// Shows one page at a time, with Back and Next under it. `overlay` draws on top and gets the page's size on screen.
private struct PDFPageStage<Overlay: View>: View {
    let url: URL
    let pageCount: Int
    @Binding var page: Int
    let overlay: (CGSize) -> Overlay
    @State private var image: NSImage?
    @State private var failed = false

    init(url: URL, pageCount: Int, page: Binding<Int>, @ViewBuilder overlay: @escaping (CGSize) -> Overlay) {
        self.url = url
        self.pageCount = pageCount
        _page = page
        self.overlay = overlay
    }

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            GeometryReader { proxy in
                if let image {
                    let scale = min(proxy.size.width / image.size.width, proxy.size.height / image.size.height)
                    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    ZStack(alignment: .topLeading) {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                        overlay(size)
                    }
                    .frame(width: size.width, height: size.height)
                    .overlay(Rectangle().strokeBorder(Theme.hairline).allowsHitTesting(false))
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                } else if failed {
                    Text("This page can’t be shown.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.warning)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: 600)
            if pageCount > 1 {
                HStack(spacing: Theme.Space.m) {
                    Button { page -= 1 } label: { Label("Back", systemImage: "chevron.left") }
                        .disabled(page <= 0)
                    Text("Page \(page + 1) of \(pageCount)")
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                    Button { page += 1 } label: {
                        HStack(spacing: 4) {
                            Text("Next")
                            Image(systemName: "chevron.right")
                        }
                    }
                    .disabled(page >= pageCount - 1)
                }
                .buttonStyle(QuietButtonStyle())
                .frame(maxWidth: .infinity)
            }
        }
        .task(id: "\(url.path)#\(page)") { await load() }
    }

    private func load() async {
        image = nil
        failed = false
        let url = url, page = page
        let loaded = await Task.detached(priority: .userInitiated) {
            try? PDFTools.pageImage(url, page: page, maxPixels: 1800)
        }.value
        guard !Task.isCancelled else { return }
        image = loaded.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
        failed = loaded == nil
    }
}

/// How many pages a PDF has, or why it can't be opened.
private enum PDFCheck {
    static func pages(of url: URL) async -> Result<Int, Error> {
        await Task.detached(priority: .userInitiated) {
            Result { try PDFTools.open(url).pageCount }
        }.value
    }
}

private struct Problem: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.system(size: 13))
            .foregroundStyle(Theme.warning)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Organize PDF

struct PDFOrganizeView: View {
    struct Tile: Identifiable, Equatable {
        let id = UUID()
        let page: Int
        var turn = 0
    }

    @StateObject private var model = FileJobModel(policy: ToolID.pdfOrganize.inputPolicy)
    @EnvironmentObject private var appState: AppState
    @State private var tiles: [Tile] = []
    @State private var original: [Tile] = []
    @State private var history: [[Tile]] = []
    @State private var thumbnails: [Int: NSImage] = [:]
    @State private var selected: Set<UUID> = []
    @State private var dragged: UUID?
    @State private var problem: String?

    var body: some View {
        ToolScaffold(tool: .pdfOrganize, model: model, actionTitle: "Save New PDF",
                     canRun: !tiles.isEmpty && tiles != original, allowsAutoRun: false) {
            if let problem {
                Problem(text: problem)
            } else {
                toolbar
                Text(selected.isEmpty ? "Drag a page to move it. Click a page to pick it, then use the buttons."
                                      : "\(selected.count) page\(selected.count == 1 ? "" : "s") picked. Click again to let go.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 118, maximum: 150), spacing: Theme.Space.m)], spacing: Theme.Space.m) {
                    ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                        pageTile(tile, position: index + 1)
                    }
                }
            }
        } run: {
            save()
        }
        .task(id: model.inputs.first) { await load() }
    }

    private var toolbar: some View {
        HStack(spacing: Theme.Space.s) {
            Group {
                Button { turn(-90) } label: { Label("Turn Left", systemImage: "rotate.left") }
                Button { turn(90) } label: { Label("Turn Right", systemImage: "rotate.right") }
                Button { move(-1) } label: { Image(systemName: "arrow.left") }
                    .help("Move earlier")
                    .accessibilityLabel("Move earlier")
                Button { move(1) } label: { Image(systemName: "arrow.right") }
                    .help("Move later")
                    .accessibilityLabel("Move later")
                Button { delete() } label: { Label("Delete", systemImage: "trash") }
                    .disabled(selected.count >= tiles.count)
                    .help("The page is left out of the new PDF. Your original keeps it.")
            }
            .disabled(selected.isEmpty)
            Spacer()
            Button("Undo") {
                if let last = history.popLast() { tiles = last; selected = [] }
            }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(history.isEmpty)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(model.isRunning)
    }

    private func pageTile(_ tile: Tile, position: Int) -> some View {
        let isSelected = selected.contains(tile.id)
        return VStack(spacing: 6) {
            ZStack {
                if let image = thumbnails[tile.page] {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .overlay(Rectangle().strokeBorder(Theme.hairline))
                        .rotationEffect(.degrees(Double(tile.turn)))
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: 104, height: 104)
            Text("\(position)")
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Theme.highlight : Theme.secondaryInk)
        }
        .padding(Theme.Space.s)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(isSelected ? Theme.highlight.opacity(0.10) : Theme.well))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile)
            .strokeBorder(isSelected ? Theme.highlight : .clear, lineWidth: 2))
        .contentShape(Rectangle())
        .onTapGesture { toggle(tile) }
        .onDrag {
            dragged = tile.id
            return NSItemProvider(object: tile.id.uuidString as NSString)
        }
        .onDrop(of: [.text], delegate: PageDrop(target: tile.id, dragged: $dragged) { reorder($0, onto: $1) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(position)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle(tile) }
    }

    private func toggle(_ tile: Tile) {
        if selected.contains(tile.id) { selected.remove(tile.id) } else { selected.insert(tile.id) }
    }

    private struct PageDrop: DropDelegate {
        let target: UUID
        @Binding var dragged: UUID?
        let move: (UUID, UUID) -> Void

        func validateDrop(info: DropInfo) -> Bool { dragged != nil }
        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
        func performDrop(info: DropInfo) -> Bool {
            guard let page = dragged else { return false }
            dragged = nil
            if page != target { move(page, target) }
            return true
        }
    }

    // MARK: Changes

    private func change(_ edit: (inout [Tile]) -> Void) {
        var next = tiles
        edit(&next)
        guard next != tiles else { return }
        history.append(tiles)
        withAnimation(.easeOut(duration: 0.2)) { tiles = next }
        model.clearResults()
    }

    private func turn(_ degrees: Int) {
        change { tiles in
            for index in tiles.indices where selected.contains(tiles[index].id) {
                tiles[index].turn = (tiles[index].turn + degrees + 360) % 360
            }
        }
    }

    /// Moves the picked pages one place, keeping their own order.
    private func move(_ step: Int) {
        change { tiles in
            let order = step < 0 ? Array(tiles.indices) : tiles.indices.reversed()
            for index in order where selected.contains(tiles[index].id) {
                let next = index + step
                if tiles.indices.contains(next), !selected.contains(tiles[next].id) { tiles.swapAt(index, next) }
            }
        }
    }

    private func delete() {
        change { $0.removeAll { selected.contains($0.id) } }
        selected = []
    }

    private func reorder(_ page: UUID, onto target: UUID) {
        change { tiles in
            guard let from = tiles.firstIndex(where: { $0.id == page }),
                  let to = tiles.firstIndex(where: { $0.id == target }) else { return }
            tiles.insert(tiles.remove(at: from), at: to)
        }
    }

    // MARK: Load and save

    private func load() async {
        tiles = []
        original = []
        history = []
        selected = []
        thumbnails = [:]
        problem = nil
        guard let url = model.inputs.first else { return }
        let check = await PDFCheck.pages(of: url)
        guard !Task.isCancelled else { return }
        switch check {
        case .failure(let error):
            problem = error.localizedDescription
            return
        case .success(let count):
            original = (0..<count).map { Tile(page: $0) }
            tiles = original
        }
        if appState.isAutomated, tiles.count > 1 {
            change { $0.reverse() }
            save()
        }
        // Pages appear as they are drawn, so a long PDF doesn't keep you waiting.
        let pictures = AsyncStream<(Int, CGImage)> { stream in
            let work = Task.detached(priority: .userInitiated) {
                if let document = try? PDFTools.open(url) {
                    for index in 0..<document.pageCount where !Task.isCancelled {
                        autoreleasepool {
                            if let image = document.page(at: index)?.thumbnail(of: NSSize(width: 240, height: 240), for: .cropBox)
                                .cgImage(forProposedRect: nil, context: nil, hints: nil) {
                                stream.yield((index, image))
                            }
                        }
                    }
                }
                stream.finish()
            }
            stream.onTermination = { _ in work.cancel() }
        }
        for await (index, image) in pictures {
            thumbnails[index] = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        }
    }

    private func save() {
        let plan = tiles.map { PDFPagePlan(page: $0.page, turn: $0.turn) }
        model.runEach { url, folder, _ in
            let output = try PDFTools.organize(url, pages: plan, outputFolder: folder)
            return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(plan.count) page\(plan.count == 1 ? "" : "s")")
        }
    }
}

// MARK: - Sign PDF

struct PDFSignView: View {
    enum Way: String, CaseIterable, Identifiable {
        case draw = "Draw it", type = "Type it"
        var id: String { rawValue }
    }

    /// Where the middle of the signature is on a page, and the page's shape (width ÷ height).
    struct Spot: Equatable {
        var center: CGPoint
        var pageAspect: CGFloat
    }

    @StateObject private var model = FileJobModel(policy: ToolID.pdfSign.inputPolicy)
    @EnvironmentObject private var appState: AppState
    @State private var way: Way = .draw
    @State private var ink: PDFSignature.Ink = .black
    @State private var strokes: [[CGPoint]] = []
    @State private var name = ""
    @State private var width: CGFloat = 0.3
    @State private var spots: [Int: Spot] = [:]
    @State private var pageCount = 0
    @State private var page = 0
    @State private var grab: CGSize?
    @State private var problem: String?

    private var signature: PDFSignature? {
        way == .draw ? PDFSignature(strokes: strokes, ink: ink) : PDFSignature(name: name, ink: ink)
    }

    var body: some View {
        let signature = signature
        ToolScaffold(tool: .pdfSign, model: model, actionTitle: "Save Signed PDF",
                     canRun: signature != nil && !spots.isEmpty && problem == nil, allowsAutoRun: false) {
            if let problem {
                Problem(text: problem)
            } else {
                HStack(spacing: Theme.Space.l) {
                    Picker("Signature", selection: $way) {
                        ForEach(Way.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    Picker("Ink", selection: $ink) {
                        ForEach(PDFSignature.Ink.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                if way == .draw {
                    SignaturePad(strokes: $strokes, ink: ink)
                } else {
                    TextField("Your name", text: $name, prompt: Text("Your name"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .frame(maxWidth: 320)
                }
                if let signature, let url = model.inputs.first, pageCount > 0 {
                    Hairline()
                    HStack(spacing: Theme.Space.m) {
                        Text(spots[page] == nil ? "Now click on the page where it should go." : "Drag it to move it.")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text("Size")
                        Slider(value: $width, in: 0.1...0.7)
                            .frame(width: 140)
                            .accessibilityLabel("Signature size")
                        Button("Remove from This Page") { spots[page] = nil }
                            .buttonStyle(QuietButtonStyle())
                            .disabled(spots[page] == nil)
                    }
                    PDFPageStage(url: url, pageCount: pageCount, page: $page) { size in
                        signatureLayer(signature, size: size)
                    }
                } else {
                    Text("Make your signature first. Then you can put it on the page.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Text("This puts a picture of your signature on the page. It is not a digital certificate. One Tool doesn’t keep your signature.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } run: {
            save()
        }
        .task(id: model.inputs.first) { await load() }
        .onChange(of: spots) { model.clearResults() }
    }

    /// The signature's place on a page, kept inside the edges. Normalized.
    private func box(_ spot: Spot, aspect: CGFloat) -> CGRect {
        var w = width, h = width * spot.pageAspect / aspect
        if h > 0.9 { w *= 0.9 / h; h = 0.9 }
        return CGRect(x: min(max(spot.center.x - w / 2, 0), 1 - w), y: min(max(spot.center.y - h / 2, 0), 1 - h), width: w, height: h)
    }

    private func signatureLayer(_ signature: PDFSignature, size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let spot = spots[page], let image = signature.image(width: 900) {
                let place = box(spot, aspect: signature.aspect)
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .overlay(Rectangle().strokeBorder(Theme.control, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .frame(width: place.width * size.width, height: place.height * size.height)
                    .offset(x: place.minX * size.width, y: place.minY * size.height)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                let point = CGPoint(x: value.location.x / size.width, y: value.location.y / size.height)
                if grab == nil {
                    // Grabbed the signature: keep it under the mouse where you took hold. Clicked elsewhere: it jumps there.
                    if let spot = spots[page], case let place = box(spot, aspect: signature.aspect), place.contains(point) {
                        grab = CGSize(width: place.midX - point.x, height: place.midY - point.y)
                    } else {
                        grab = .zero
                    }
                }
                spots[page] = Spot(center: CGPoint(x: point.x + (grab?.width ?? 0), y: point.y + (grab?.height ?? 0)),
                                   pageAspect: size.width / size.height)
            }
            .onEnded { _ in grab = nil })
        .accessibilityElement()
        .accessibilityLabel(spots[page] == nil ? "Page \(page + 1), not signed" : "Page \(page + 1), signed")
        .accessibilityAction(named: "Sign at the bottom right") {
            spots[page] = Spot(center: CGPoint(x: 0.75, y: 0.85), pageAspect: size.width / size.height)
        }
    }

    private func load() async {
        spots = [:]
        page = 0
        pageCount = 0
        problem = nil
        guard let url = model.inputs.first else { return }
        let check = await PDFCheck.pages(of: url)
        guard !Task.isCancelled else { return }
        switch check {
        case .failure(let error): problem = error.localizedDescription
        case .success(let count): pageCount = count
        }
        if appState.isAutomated, pageCount > 0 {
            way = .type
            name = "Ada Example"
            spots[0] = Spot(center: CGPoint(x: 0.7, y: 0.8), pageAspect: 595 / 842)
            // Wait a moment, so the change of `spots` doesn't clear the results.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    private func save() {
        guard let signature else { return }
        let places = spots.map { PDFSignaturePlace(page: $0.key, box: box($0.value, aspect: signature.aspect)) }
        model.runEach { url, folder, _ in
            let output = try PDFTools.sign(url, signature: signature, places: places, outputFolder: folder)
            return JobOutput(files: [output],
                             detail: "\(output.lastPathComponent) · signed on \(places.count) page\(places.count == 1 ? "" : "s")")
        }
    }
}

/// A sheet of paper to sign on with the mouse or trackpad.
private struct SignaturePad: View {
    @Binding var strokes: [[CGPoint]]
    let ink: PDFSignature.Ink
    @State private var current: [CGPoint] = []

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Canvas { context, _ in
                for points in strokes + [current] {
                    guard let first = points.first else { continue }
                    var path = Path()
                    path.move(to: first)
                    points.dropFirst().forEach { path.addLine(to: $0) }
                    context.stroke(path, with: .color(Color(cgColor: ink.color)),
                                   style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(height: 150)
            .frame(maxWidth: 520)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(Theme.onControl)) // paper: white in both modes
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile).strokeBorder(Theme.hairline))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { current.append($0.location) }
                .onEnded { _ in
                    if current.count > 1 { strokes.append(current) }
                    current = []
                })
            .accessibilityLabel("Signature pad")
            .accessibilityHint("To sign without drawing, choose Type it.")
            HStack(spacing: Theme.Space.m) {
                Text(strokes.isEmpty ? "Hold the mouse or trackpad button and sign here." : "Not right? Clear it and try again.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Clear") { strokes = [] }
                    .buttonStyle(TextLinkStyle())
                    .disabled(strokes.isEmpty)
            }
        }
    }
}

// MARK: - Redact PDF

struct PDFRedactView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.pdfRedact.inputPolicy)
    @EnvironmentObject private var appState: AppState
    @State private var boxes: [PDFRedaction] = []
    @State private var history: [[PDFRedaction]] = []
    @State private var draft: CGRect?
    @State private var words = ""
    @State private var message: String?
    @State private var isSearching = false
    @State private var pageCount = 0
    @State private var page = 0
    @State private var problem: String?

    var body: some View {
        ToolScaffold(tool: .pdfRedact, model: model, actionTitle: "Save Redacted PDF",
                     canRun: !boxes.isEmpty && !isSearching && problem == nil, allowsAutoRun: false) {
            if let problem {
                Problem(text: problem)
            } else {
                HStack(spacing: Theme.Space.s) {
                    TextField("Words", text: $words, prompt: Text("A name or words to black out"))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .frame(maxWidth: 280)
                        .onSubmit { hideWords() }
                    Button("Black Out Words") { hideWords() }
                        .disabled(words.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Find Private Info") { hidePrivateInfo() }
                        .help("Emails, phone and card numbers, bank accounts, IP addresses and API keys")
                    if isSearching { ProgressView().controlSize(.small) }
                }
                .buttonStyle(QuietButtonStyle())
                .disabled(isSearching || model.isRunning)
                HStack {
                    Text(message ?? "Or drag on the page to draw a black box.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Undo") { if let last = history.popLast() { boxes = last; message = nil } }
                        .keyboardShortcut("z", modifiers: .command)
                        .disabled(history.isEmpty)
                    Button("Clear") { change { $0 = [] }; message = nil }
                        .disabled(boxes.isEmpty)
                }
                .buttonStyle(QuietButtonStyle())
                if let url = model.inputs.first, pageCount > 0 {
                    PDFPageStage(url: url, pageCount: pageCount, page: $page) { size in boxLayer(size: size) }
                }
                Text("Look at every page before you share it. The finder can miss things. In the new PDF each page is a picture, so nobody can copy out what is under a box. That also means you can’t select its text.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } run: {
            save()
        }
        .task(id: model.inputs.first) { await load() }
    }

    private func boxLayer(size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array((boxes.filter { $0.page == page }.map(\.box) + (draft.map { [$0] } ?? [])).enumerated()), id: \.offset) { _, box in
                Rectangle()
                    .fill(Color.black) // the same black the file gets
                    .frame(width: box.width * size.width, height: box.height * size.height)
                    .offset(x: box.minX * size.width, y: box.minY * size.height)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { draft = rect($0, in: size) }
            .onEnded { value in
                let box = rect(value, in: size)
                draft = nil
                if box.width > 0.004, box.height > 0.003 {
                    change { $0.append(PDFRedaction(page: page, box: box)) }
                    message = nil
                }
            })
        .accessibilityElement()
        .accessibilityLabel("Page \(page + 1), \(boxes.filter { $0.page == page }.count) black boxes")
    }

    private func rect(_ drag: DragGesture.Value, in size: CGSize) -> CGRect {
        func place(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(max(point.x / size.width, 0), 1), y: min(max(point.y / size.height, 0), 1))
        }
        let a = place(drag.startLocation), b = place(drag.location)
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    private func change(_ edit: (inout [PDFRedaction]) -> Void) {
        history.append(boxes)
        edit(&boxes)
        model.clearResults()
    }

    private func hideWords() {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        search(nothing: "“\(text)” isn’t in this PDF.") { try PDFTools.findWords(text, in: $0) }
    }

    private func hidePrivateInfo() {
        search(nothing: "No private info found. Please check the pages yourself too.") { try PDFTools.findPrivateInfo(in: $0) }
    }

    private func search(nothing: String, _ find: @escaping @Sendable (URL) throws -> [PDFRedaction]) {
        guard let url = model.inputs.first, !isSearching else { return }
        isSearching = true
        message = "Looking through \(pageCount) page\(pageCount == 1 ? "" : "s")…"
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try find(url) } }.value
            isSearching = false
            guard model.inputs.first == url else { return }
            switch result {
            case .failure(let error):
                message = error.localizedDescription
            case .success(let found):
                let new = found.filter { !boxes.contains($0) }
                guard !found.isEmpty else { message = nothing; return }
                guard !new.isEmpty else { message = "Those are already blacked out."; return }
                change { $0 += new }
                let pages = Set(new.map(\.page)).sorted()
                message = "\(new.count) place\(new.count == 1 ? "" : "s") blacked out on \(pages.count) page\(pages.count == 1 ? "" : "s")."
                if !pages.contains(page) { page = pages[0] }
            }
        }
    }

    private func load() async {
        boxes = []
        history = []
        message = nil
        page = 0
        pageCount = 0
        problem = nil
        guard let url = model.inputs.first else { return }
        let check = await PDFCheck.pages(of: url)
        guard !Task.isCancelled else { return }
        switch check {
        case .failure(let error): problem = error.localizedDescription
        case .success(let count): pageCount = count
        }
        if appState.isAutomated, pageCount > 0 {
            boxes = [PDFRedaction(page: 0, box: CGRect(x: 0.1, y: 0.1, width: 0.4, height: 0.05))]
            save()
        }
    }

    private func save() {
        let boxes = boxes
        model.runEach { url, folder, progress in
            let output = try PDFTools.redact(url, boxes: boxes, outputFolder: folder, progress: progress)
            return JobOutput(files: [output],
                             detail: "\(output.lastPathComponent) · \(boxes.count) black box\(boxes.count == 1 ? "" : "es")")
        }
    }
}
