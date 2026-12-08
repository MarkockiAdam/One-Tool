import AppKit
import Foundation
import OneToolKit
import ServiceManagement

/// Watches the screenshot folder, reads and names new screenshots, and keeps the searchable library.
@MainActor
final class ScreenshotService: ObservableObject {
    static let shared = ScreenshotService()

    enum CaptureMode { case area, window, screen }

    @Published private(set) var records: [ScreenshotRecord] = []
    @Published private(set) var isWorking = false
    @Published private(set) var lastCleanup: [FileMove] = []
    @Published var message: String?
    /// nil until One Tool has tried to read the screenshot folder this run.
    @Published private(set) var folderAccess: Bool?
    @Published private(set) var screenRecordingAllowed = CGPreflightScreenCaptureAccess()

    @Published var autoName: Bool { didSet { defaults.set(autoName, forKey: Keys.autoName) } }
    @Published var useSmartNames: Bool { didSet { defaults.set(useSmartNames, forKey: Keys.smartNames) } }
    @Published var autoTidy: Bool { didSet { defaults.set(autoTidy, forKey: Keys.autoTidy) } }

    let folder: URL
    let smartNamesAvailable = SmartNamer.isAvailable

    private enum Keys {
        static let autoName = "autoNameScreenshots"
        static let smartNames = "smartScreenshotNames"
        static let autoTidy = "autoTidyScreenshots"
    }

    private let defaults = UserDefaults.standard
    private let store: ScreenshotIndexStore
    private var watcher: DispatchSourceFileSystemObject?
    private var pendingScan: Task<Void, Never>?
    private var busyPaths: Set<String> = []
    private let startedAt = Date()

    private init() {
        let defaults = UserDefaults.standard
        // Overridable for the automated UI test.
        folder = defaults.string(forKey: "OneToolScreenshotFolder").map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? ScreenshotFolder.systemLocation
        let store = defaults.string(forKey: "OneToolScreenshotIndex").map { ScreenshotIndexStore(fileURL: URL(fileURLWithPath: $0)) }
            ?? .standard
        self.store = store
        autoName = defaults.object(forKey: Keys.autoName) as? Bool ?? true
        useSmartNames = defaults.object(forKey: Keys.smartNames) as? Bool ?? true
        autoTidy = defaults.object(forKey: Keys.autoTidy) as? Bool ?? false
        records = store.load()
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .sorted { $0.created > $1.created }
    }

    var unnamedCount: Int { records.filter { !$0.renamed && $0.title != nil }.count }
    var recent: [ScreenshotRecord] { Array(records.prefix(6)) }

    // MARK: Watching

    func start() {
        guard watcher == nil else { return }
        let descriptor = open(folder.path, O_EVTONLY)
        folderAccess = descriptor >= 0
        if descriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename], queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.scheduleScan() }
            }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            watcher = source
        }
        Task { await scan(renameNew: autoName) }
    }

    /// Asks for the screenshot folder on purpose, from the Welcome set-up page.
    /// macOS shows its own prompt the first time, so the check runs off the main thread.
    @discardableResult
    func requestFolderAccess() async -> Bool {
        let path = folder.path
        let allowed = await Task.detached(priority: .userInitiated) {
            (try? FileManager.default.contentsOfDirectory(atPath: path)) != nil
        }.value
        folderAccess = allowed
        if allowed { start() }
        return allowed
    }

    /// Screen Recording is only needed for Capture in the menu bar.
    func requestScreenRecording() {
        if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
        refreshScreenRecording()
    }

    func refreshScreenRecording() {
        screenRecordingAllowed = CGPreflightScreenCaptureAccess()
    }

    private func scheduleScan() {
        pendingScan?.cancel()
        pendingScan = Task { [weak self] in
            // macOS writes a hidden temp file first; wait for the final file to settle.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.scan(renameNew: self.autoName)
        }
    }

    /// Indexes screenshots that aren't in the library yet. Only screenshots taken while One Tool is
    /// running are renamed automatically; older ones are just made searchable.
    func scan(renameNew: Bool, renameAll: Bool = false) async {
        let known = Set(records.map(\.path))
        let candidates = ScreenshotFolder.screenshots(in: folder)
            .filter { !known.contains($0.path) && !busyPaths.contains($0.path) }
            .prefix(400)
        guard !candidates.isEmpty else { return }
        isWorking = true
        defer { isWorking = false }
        let smart = useSmartNames && smartNamesAvailable
        for url in candidates {
            busyPaths.insert(url.path)
            let isNew = ScreenshotFolder.creationDate(of: url) >= startedAt.addingTimeInterval(-10)
            let rename = renameAll || (renameNew && isNew)
            let record = try? await Task.detached(priority: .utility) {
                try await ScreenshotProcessor.process(url, rename: rename, useSmartNames: smart)
            }.value
            busyPaths.remove(url.path)
            guard var record else { continue }
            if autoTidy && isNew, let moved = try? DesktopCleanup.apply(DesktopCleanup.plan(single: record.url)).first {
                record.path = moved.to
            }
            upsert(record)
        }
        save()
    }

    /// Reads every screenshot in the folder and gives all of them descriptive names.
    func scanAndNameAll() async {
        // Let any scan that is already running finish first, so nothing is skipped.
        while isWorking { try? await Task.sleep(nanoseconds: 200_000_000) }
        await scan(renameNew: true, renameAll: true)
        nameAll()
    }

    // MARK: Actions

    func nameAll() {
        var renamed = 0
        for record in records where !record.renamed {
            if rename(record, notify: false) { renamed += 1 }
        }
        save()
        message = renamed == 0 ? "Every screenshot already has a name." : "Renamed \(renamed) screenshot\(renamed == 1 ? "" : "s")."
    }

    @discardableResult
    func rename(_ record: ScreenshotRecord, notify: Bool = true) -> Bool {
        guard let title = record.title, FileManager.default.fileExists(atPath: record.path) else { return false }
        guard let newURL = try? ScreenshotProcessor.renamed(record.url, title: title, date: record.created) else {
            if notify { message = "Couldn’t rename “\(record.name)”." }
            return false
        }
        var updated = record
        updated.path = newURL.path
        updated.renamed = true
        replace(record, with: updated)
        if notify { save() }
        return true
    }

    func moveToTrash(_ record: ScreenshotRecord) {
        do {
            try FileManager.default.trashItem(at: record.url, resultingItemURL: nil)
            records.removeAll { $0.id == record.id }
            save()
        } catch {
            message = error.localizedDescription
        }
    }

    func copyText(_ record: ScreenshotRecord) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(record.text, forType: .string)
        message = record.text.isEmpty ? "No text found in this screenshot." : "Text copied."
    }

    func copyImage(_ record: ScreenshotRecord) {
        guard let image = NSImage(contentsOf: record.url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        message = "Image copied."
    }

    func capture(_ mode: CaptureMode) {
        let name = ScreenshotNamer.fileName(title: nil, date: Date(), pathExtension: "png")
        let output = folder.appendingPathComponent(name)
        var arguments: [String]
        switch mode {
        case .area: arguments = ["-i"]
        case .window: arguments = ["-iW"]
        case .screen: arguments = []
        }
        arguments.append(output.path)
        Task {
            try? await ProcessRunner.run("/usr/sbin/screencapture", arguments)
            guard FileManager.default.fileExists(atPath: output.path) else { return } // cancelled with Esc
            await scan(renameNew: autoName)
        }
    }

    func cleanUpDesktop() {
        do {
            let moves = try DesktopCleanup.apply(DesktopCleanup.plan(from: folder))
            lastCleanup = moves
            applyMoves(moves)
            message = moves.isEmpty ? "No screenshots to tidy." : "Moved \(moves.count) screenshot\(moves.count == 1 ? "" : "s") to Pictures › Screenshots."
        } catch {
            message = error.localizedDescription
        }
    }

    func undoCleanup() {
        do {
            let count = try DesktopCleanup.undo(lastCleanup)
            applyMoves(lastCleanup.map { FileMove(from: $0.to, to: $0.from) })
            lastCleanup = []
            message = "Put \(count) screenshot\(count == 1 ? "" : "s") back."
        } catch {
            message = error.localizedDescription
        }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                message = "Couldn’t change Launch at Login: \(error.localizedDescription)"
            }
            objectWillChange.send()
        }
    }

    // MARK: Storage

    private func applyMoves(_ moves: [FileMove]) {
        let map = Dictionary(moves.map { ($0.from, $0.to) }, uniquingKeysWith: { first, _ in first })
        records = records.map { record in
            guard let destination = map[record.path] else { return record }
            var moved = record
            moved.path = destination
            return moved
        }
        save()
    }

    private func upsert(_ record: ScreenshotRecord) {
        records.removeAll { $0.path == record.path }
        records.append(record)
        records.sort { $0.created > $1.created }
    }

    private func replace(_ old: ScreenshotRecord, with new: ScreenshotRecord) {
        if let index = records.firstIndex(where: { $0.id == old.id }) { records[index] = new }
    }

    private func save() {
        try? store.save(records)
    }
}

private extension DesktopCleanup {
    static func plan(single url: URL) -> [FileMove] {
        plan(from: url.deletingLastPathComponent()).filter { $0.from == url.path }
    }
}
