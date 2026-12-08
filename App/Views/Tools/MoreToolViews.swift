import AppKit
import OneToolKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Fit to Size

struct FitToSizeView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.fitToSize.inputPolicy)
    @State private var preset: Int64 = 1_000_000
    @State private var useCustom = false
    @State private var customMB = 3.0

    private var target: Int64 {
        guard useCustom else { return preset }
        let megabytes = customMB.isFinite ? min(max(customMB, 0), 100_000) : 0
        return Int64(megabytes * 1_000_000)
    }

    var body: some View {
        ToolScaffold(tool: .fitToSize, model: model, actionTitle: "Make Smaller", canRun: target >= 10_000) {
            Picker("Must be under", selection: $preset) {
                ForEach(SizeTarget.presets) { Text($0.label).tag($0.bytes) }
            }
            .fixedSize()
            .disabled(useCustom)
            .tint(Theme.ink) // menu text in ink, not the accent green
            HStack {
                Toggle("Custom size", isOn: $useCustom)
                if useCustom {
                    TextField("MB", value: $customMB, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                    Text("MB")
                }
            }
            Text("Images become JPEG, PDFs stay PDF, videos become MP4. One Tool keeps the best quality that still fits.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let limit = target
            model.runEach { url, folder, progress in
                let result = try await SizeFitter.fit(url, maxBytes: limit, outputFolder: folder, progress: progress)
                var detail = "\(result.output.lastPathComponent) · \(FileInfo.comparison(from: result.inputBytes, to: result.outputBytes))"
                if !result.metTarget {
                    detail += "\nCouldn’t get under \(FileInfo.formatted(limit)). This is the smallest it can go."
                }
                return JobOutput(files: [result.output], detail: detail)
            }
        }
    }
}

// MARK: - PDF: lock / unlock

struct PDFPasswordView: View {
    let tool: ToolID
    @StateObject private var model: FileJobModel
    @State private var password = ""
    @State private var confirmation = ""
    @EnvironmentObject private var appState: AppState

    init(tool: ToolID) {
        self.tool = tool
        _model = StateObject(wrappedValue: FileJobModel(policy: tool.inputPolicy))
    }

    private var locking: Bool { tool == .pdfProtect }
    private var mismatch: Bool { locking && !confirmation.isEmpty && confirmation != password }
    private var ready: Bool { !password.isEmpty && (!locking || confirmation == password) }

    var body: some View {
        ToolScaffold(tool: tool, model: model, actionTitle: locking ? "Lock" : "Unlock", canRun: ready) {
            SecureField("Password", text: $password)
                .textFieldStyle(.roundedBorder)
                .frame(width: 260)
            if locking {
                SecureField("Type it again", text: $confirmation)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 260)
                if mismatch {
                    Label("The two passwords don’t match.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                }
            }
            Text(locking
                 ? "Write the password down. Nobody, including One Tool, can open the file without it."
                 : "Only for PDFs you’re allowed to open. Copy and print limits are removed too.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let secret = password
            let locking = self.locking
            model.runEach { url, folder, _ in
                let output = try locking
                    ? PDFTools.protect(url, password: secret, outputFolder: folder)
                    : PDFTools.unlock(url, password: secret, outputFolder: folder)
                return JobOutput(files: [output],
                                 detail: "\(output.lastPathComponent) · \(locking ? "needs the password to open" : "opens without a password")")
            }
        }
        .onAppear {
            // The automated UI test can't type, so it uses a fixed password.
            if appState.isAutomated && password.isEmpty {
                password = "onetool"
                confirmation = "onetool"
            }
        }
    }
}

// MARK: - PDF: watermark & page numbers

struct PDFStampView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.pdfStamp.inputPolicy)
    @State private var addWatermark = false
    @State private var watermark = "DRAFT"
    @State private var opacity = 0.18
    @State private var addNumbers = true
    @State private var style: PageNumberStyle = .ofTotal

    private var ready: Bool {
        addNumbers || (addWatermark && !watermark.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        ToolScaffold(tool: .pdfStamp, model: model, actionTitle: "Add to Pages", canRun: ready) {
            Toggle("Page numbers", isOn: $addNumbers)
            if addNumbers {
                Picker("Style", selection: $style) {
                    ForEach(PageNumberStyle.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .padding(.leading, 20)
            }
            Toggle("Watermark", isOn: $addWatermark)
            if addWatermark {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("e.g. DRAFT, CONFIDENTIAL, your name", text: $watermark)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 300)
                    HStack {
                        Text("Light")
                        Slider(value: $opacity, in: 0.08...0.5).frame(width: 180)
                        Text("Strong")
                    }
                    .font(.callout)
                }
                .padding(.leading, 20)
            }
            Text("Text on the pages stays sharp and selectable. Links and form fields are not kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let options = PDFStampOptions(watermark: addWatermark ? watermark : "", watermarkOpacity: opacity,
                                          pageNumbers: addNumbers ? style : nil)
            model.runEach(concurrency: 2) { url, folder, _ in
                let output = try PDFTools.stamp(url, options: options, outputFolder: folder)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(PDFTools.pageCount(of: output) ?? 0) pages")
            }
        }
    }
}

// MARK: - PDF: rotate

struct PDFRotateView: View {
    enum Turn: Int, CaseIterable, Identifiable {
        case right = 90, upsideDown = 180, left = 270
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .right: return "90° right"
            case .upsideDown: return "180°"
            case .left: return "90° left"
            }
        }
    }

    @StateObject private var model = FileJobModel(policy: ToolID.pdfRotate.inputPolicy)
    @State private var turn: Turn = .right
    @State private var onlySome = false
    @State private var pages = ""

    var body: some View {
        ToolScaffold(tool: .pdfRotate, model: model, actionTitle: "Rotate",
                     canRun: !onlySome || !pages.trimmingCharacters(in: .whitespaces).isEmpty) {
            Picker("Turn", selection: $turn) {
                ForEach(Turn.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Toggle("Only some pages", isOn: $onlySome)
            if onlySome {
                HStack {
                    Text("Pages")
                    TextField("e.g. 2, 5-7", text: $pages)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
                .padding(.leading, 20)
            }
        } run: {
            let degrees = turn.rawValue
            let selection = onlySome ? pages : ""
            model.runEach { url, folder, _ in
                let output = try PDFTools.rotate(url, degrees: degrees, pages: selection, outputFolder: folder)
                return JobOutput(files: [output], detail: output.lastPathComponent)
            }
        }
    }
}

// MARK: - PDF: to text

struct PDFToTextView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.pdfToText.inputPolicy)
    @State private var readScans = true

    var body: some View {
        ToolScaffold(tool: .pdfToText, model: model, actionTitle: "Get Text") {
            Toggle("Read scanned pages too (on-device text recognition)", isOn: $readScans)
            Text("The text is saved as a .txt file next to the PDF. It opens in TextEdit, Word, Notes or Pages.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let readScans = self.readScans
            model.runEach { url, folder, progress in
                let result = try PDFTools.extractText(url, readScans: readScans, outputFolder: folder, progress: progress)
                var detail = "\(result.output.lastPathComponent) · \(result.pageCount) page\(result.pageCount == 1 ? "" : "s")"
                if result.scannedPages > 0 { detail += " · \(result.scannedPages) read from scans" }
                return JobOutput(files: [result.output], detail: detail)
            }
        }
    }
}

// MARK: - Video & audio: time range fields

/// "From … to …" fields that accept 83, 1:23 or 1:02:03.
struct TimeRangeFields: View {
    @Binding var start: String
    @Binding var end: String

    static func isValid(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty || MediaTime.parse(text) != nil
    }

    var body: some View {
        HStack {
            Text("From")
            TextField("0:00", text: $start)
                .textFieldStyle(.roundedBorder)
                .frame(width: 80)
            Text("to")
            TextField("the end", text: $end)
                .textFieldStyle(.roundedBorder)
                .frame(width: 80)
            if !Self.isValid(start) || !Self.isValid(end) {
                Label("Type times like 1:23", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.orange)
            }
        }
    }
}

struct TrimMediaView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.trimMedia.inputPolicy)
    @State private var start = ""
    @State private var end = ""
    @State private var duration: Double?

    private var startSeconds: Double { MediaTime.parse(start) ?? 0 }
    private var endSeconds: Double? { MediaTime.parse(end) }
    private var ready: Bool {
        TimeRangeFields.isValid(start) && TimeRangeFields.isValid(end) && (endSeconds.map { $0 > startSeconds } ?? true)
    }

    var body: some View {
        ToolScaffold(tool: .trimMedia, model: model, actionTitle: "Trim", canRun: ready) {
            if let duration, let url = model.inputs.first {
                MediaScrubber(url: url, duration: duration,
                              start: ScrubberTimes.start($start),
                              end: ScrubberTimes.end($end, start: startSeconds, duration: duration))
                ScrubberHint(fileCount: model.inputs.count)
            }
            TimeRangeFields(start: $start, end: $end)
            Text("Or type the times. Leave “to” empty to keep everything up to the end.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let from = startSeconds
            let to = endSeconds
            model.runEach { url, folder, progress in
                let output = try await MediaTools.trim(url, from: from, to: to, outputFolder: folder, progress: progress)
                let length = await MediaTools.duration(of: output).map { MediaTime.format($0) } ?? "?"
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(length) long")
            }
        }
        .task(id: model.inputs.first) {
            start = ""
            end = ""
            if let url = model.inputs.first {
                duration = await MediaTools.duration(of: url)
            } else {
                duration = nil
            }
        }
    }
}

/// Turns the typed "From / to" text into times the scrubber can drag, and back.
enum ScrubberTimes {
    static func start(_ text: Binding<String>) -> Binding<Double> {
        Binding(get: { MediaTime.parse(text.wrappedValue) ?? 0 },
                set: { text.wrappedValue = $0 <= 0 ? "" : MediaTime.format($0) })
    }

    /// An empty "to" means the end (or, with `maxLength`, as far as allowed).
    static func end(_ text: Binding<String>, start: Double, duration: Double, maxLength: Double? = nil) -> Binding<Double> {
        let open = maxLength.map { min(duration, start + $0) } ?? duration
        return Binding(get: { MediaTime.parse(text.wrappedValue) ?? open },
                       set: { text.wrappedValue = abs($0 - open) < 0.05 ? "" : MediaTime.format($0) })
    }
}

/// One quiet line under the scrubber.
struct ScrubberHint: View {
    let fileCount: Int

    var body: some View {
        Text(fileCount > 1
             ? "Drag the green handles to choose the part to keep. The same times are used for all \(fileCount) files."
             : "Drag the green handles to choose the part to keep. Drag the middle to move it.")
            .font(.callout)
            .foregroundStyle(.secondary)
    }
}

struct VideoToGIFView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.videoToGIF.inputPolicy)
    @State private var fps = 10
    @State private var size = 480
    @State private var start = ""
    @State private var end = ""
    @State private var duration: Double?

    var body: some View {
        ToolScaffold(tool: .videoToGIF, model: model, actionTitle: "Make GIF",
                     canRun: TimeRangeFields.isValid(start) && TimeRangeFields.isValid(end)) {
            Picker("Size", selection: $size) {
                Text("Small (320 px)").tag(320)
                Text("Medium (480 px)").tag(480)
                Text("Large (720 px)").tag(720)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("Smoothness", selection: $fps) {
                Text("10 fps — smaller file").tag(10)
                Text("15 fps — smoother").tag(15)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            if let duration, let url = model.inputs.first {
                let from = MediaTime.parse(start) ?? 0
                MediaScrubber(url: url, duration: duration,
                              start: ScrubberTimes.start($start),
                              end: ScrubberTimes.end($end, start: from, duration: duration, maxLength: GIFOptions.maxSeconds),
                              maxLength: GIFOptions.maxSeconds)
                ScrubberHint(fileCount: model.inputs.count)
            }
            TimeRangeFields(start: $start, end: $end)
            Text("GIFs can be up to 20 seconds long. 3 to 6 seconds works best.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let options = GIFOptions(fps: fps, maxSize: size, start: MediaTime.parse(start) ?? 0, end: MediaTime.parse(end))
            model.runEach { url, folder, progress in
                let output = try await MediaTools.makeGIF(url, options: options, outputFolder: folder, progress: progress)
                return JobOutput(files: [output], detail: "\(output.lastPathComponent) · \(FileInfo.formatted(FileInfo.size(of: output)))")
            }
        }
        .task(id: model.inputs.first) {
            start = ""
            end = ""
            if let url = model.inputs.first {
                duration = await MediaTools.duration(of: url)
            } else {
                duration = nil
            }
        }
    }
}

// MARK: - Utilities

struct QRReadView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.qrRead.inputPolicy)

    var body: some View {
        ToolScaffold(tool: .qrRead, model: model, actionTitle: "Read Codes") {
            Text("Works with photos, screenshots and scans. You can select the result and copy it.")
                .foregroundStyle(.secondary)
        } run: {
            model.runEach(concurrency: 2) { url, _, _ in
                let codes = try QRCode.read(url)
                guard !codes.isEmpty else {
                    throw ToolError.invalidInput("No QR code or barcode found. Try a sharper or closer picture.")
                }
                return JobOutput(files: [], detail: codes.map { "\($0.kind): \($0.payload)" }.joined(separator: "\n"))
            }
        }
    }
}

struct ChecksumView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.checksum.inputPolicy)
    @State private var algorithm: ChecksumAlgorithm = .sha256
    @State private var expected = ""

    var body: some View {
        ToolScaffold(tool: .checksum, model: model, actionTitle: "Check") {
            Picker("Type", selection: $algorithm) {
                ForEach(ChecksumAlgorithm.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            TextField("Optional: paste the checksum from the website", text: $expected)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
            Text("If you paste one, One Tool tells you whether the file matches it exactly.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } run: {
            let algorithm = self.algorithm
            let expected = self.expected.trimmingCharacters(in: .whitespacesAndNewlines)
            model.runEach(concurrency: 2) { url, _, progress in
                let value = try Checksum.compute(url, algorithm: algorithm, progress: progress)
                var detail = "\(algorithm.displayName): \(value)"
                if !expected.isEmpty {
                    detail += Checksum.matches(expected, value)
                        ? "\n✅ Matches the checksum you pasted."
                        : "\n❌ Doesn’t match. The file is different from the original."
                }
                return JobOutput(files: [], detail: detail)
            }
        }
    }
}

struct QRMakeView: View {
    enum Kind: String, CaseIterable, Identifiable {
        case link = "Link", text = "Text", wifi = "Wi-Fi"
        var id: String { rawValue }
    }

    @EnvironmentObject private var appState: AppState
    @State private var kind: Kind = .link
    @State private var text = ""
    @State private var ssid = ""
    @State private var wifiPassword = ""
    @State private var security: WiFiSecurity = .wpa
    @State private var savedURL: URL?
    @State private var errorMessage: String?

    private var payload: String {
        switch kind {
        case .link, .text:
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .wifi:
            return ssid.isEmpty ? "" : QRCode.wifiPayload(ssid: ssid, password: wifiPassword, security: security)
        }
    }

    var body: some View {
        ToolPage {
            ToolHeader(tool: .qrMake)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeading(title: "What should the code open?")
                Picker("Type", selection: $kind) {
                    ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                input
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeading(title: "Your code")
                HStack(alignment: .top, spacing: Theme.Space.xl) {
                    QRPreview(payload: payload)
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text("Test it with your phone’s camera before you print it.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                        if let savedURL {
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([savedURL]) }
                                .buttonStyle(TextLinkStyle())
                                .font(.system(size: 13))
                        }
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.warning)
                        }
                    }
                }
            }
        } bar: {
            BottomBar {
                Text(payload.isEmpty ? "Type a link or some text to make a code." : "Ready. It works offline, forever.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                    .lineLimit(1)
                Spacer()
                Button("Copy Image") { copy() }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(payload.isEmpty)
                Button("Save as PNG…") { save() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(payload.isEmpty)
            }
        }
        .navigationTitle(ToolID.qrMake.title)
        .onAppear {
            if appState.isAutomated && text.isEmpty { text = "https://github.com" }
        }
    }

    @ViewBuilder private var input: some View {
        switch kind {
        case .link:
            TextField("https://…", text: $text)
                .textFieldStyle(.roundedBorder)
        case .text:
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 90)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
        case .wifi:
            TextField("Network name", text: $ssid)
                .textFieldStyle(.roundedBorder)
                .frame(width: 280)
            Picker("Security", selection: $security) {
                ForEach(WiFiSecurity.allCases) { Text($0.displayName).tag($0) }
            }
            .fixedSize()
            .tint(Theme.ink) // menu text in ink, not the accent green
            if security != .none {
                SecureField("Wi-Fi password", text: $wifiPassword)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 280)
            }
        }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "QR Code.png"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try QRCode.write(payload, to: url)
            savedURL = url
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func copy() {
        guard let image = try? QRCode.image(for: payload) else { return }
        let picture = NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([picture])
    }
}

private struct QRPreview: View {
    let payload: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.Radius.tile).fill(Color.white) // QR codes need a white background to scan
            if !payload.isEmpty, let image = try? QRCode.image(for: payload, size: 440) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .padding(6)
            } else {
                VStack(spacing: Theme.Space.s) {
                    Image(systemName: "qrcode")
                        .font(.system(size: 34, weight: .light))
                    Text("Your code appears here")
                        .font(.system(size: 12))
                }
                .foregroundStyle(Color(nsColor: .fromHex(0x8A918D)))
            }
        }
        .frame(width: 220, height: 220)
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.tile).strokeBorder(Theme.hairline))
        .accessibilityLabel(payload.isEmpty ? "No QR code yet" : "QR code preview")
    }
}
