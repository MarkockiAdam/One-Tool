import AppKit
import Foundation
import OneToolKit
import UniformTypeIdentifiers

/// Which files a tool accepts and how dropped folders are treated.
struct InputPolicy {
    var types: [UTType]
    var extensions: Set<String> = []
    var custom: ((URL) -> Bool)? = nil
    var allowsMultiple = true
    var isOrdered = false
    /// A dropped folder is itself an input (e.g. zipping a folder).
    var acceptsFolders = false
    /// A dropped folder is searched for matching files.
    var expandsFolders = true
    /// Inputs with the same key are treated as one (e.g. all parts of one split file).
    var groupKey: ((URL) -> String)? = nil
    var hint: String

    func accepts(_ url: URL) -> Bool {
        if FileInfo.isDirectory(url) && !isPackage(url) { return acceptsFolders }
        if let custom, custom(url) { return true }
        if extensions.contains(url.pathExtension.lowercased()) { return true }
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)
            ?? UTType(filenameExtension: url.pathExtension)
        guard let type else { return false }
        return types.contains { type.conforms(to: $0) }
    }

    /// Accepted files, with folders expanded where appropriate, plus how many items were skipped.
    func collect(_ urls: [URL]) -> (accepted: [URL], skipped: Int) {
        var accepted: [URL] = []
        var skipped = 0
        for url in urls {
            if accepts(url) {
                accepted.append(url)
            } else if FileInfo.isDirectory(url), expandsFolders {
                let found = filesInside(url)
                if found.isEmpty { skipped += 1 }
                accepted += found
            } else {
                skipped += 1
            }
        }
        return (accepted, skipped)
    }

    var openPanelTypes: [UTType] {
        if custom != nil || types.isEmpty { return [.item] }
        return types + extensions.compactMap { UTType(filenameExtension: $0) }
    }

    private func filesInside(_ folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentTypeKey]
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys,
                                                              options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var result: [URL] = []
        while let item = enumerator.nextObject() as? URL {
            if !FileInfo.isDirectory(item), accepts(item) { result.append(item) }
        }
        return result.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    private func isPackage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }
}

struct JobOutput: Sendable {
    var files: [URL]
    var detail: String
}

struct JobResult: Identifiable {
    let id = UUID()
    let order: Int
    let title: String
    let files: [URL]
    let detail: String
    let isError: Bool
    /// The original this result was made from (one-file-at-a-time tools only). Used for before/after.
    var source: URL? = nil
}

typealias ProgressReport = @Sendable (Double) -> Void
typealias EachWork = @Sendable (_ input: URL, _ outputFolder: URL?, _ progress: @escaping ProgressReport) async throws -> JobOutput
typealias AllWork = @Sendable (_ inputs: [URL], _ outputFolder: URL?, _ progress: @escaping ProgressReport) async throws -> JobOutput

/// State shared by every tool screen: the input list, the run, and the results.
@MainActor
final class FileJobModel: ObservableObject {
    let policy: InputPolicy

    @Published private(set) var inputs: [URL] = []
    @Published private(set) var results: [JobResult] = []
    @Published private(set) var isRunning = false
    @Published private(set) var progress: Double = 0
    @Published var notice: String?
    @Published var outputFolder: URL?

    private var runTask: Task<Void, Never>?
    private var partialProgress: [Int: Double] = [:]
    private var finishedCount = 0
    private var totalCount = 1

    init(policy: InputPolicy) {
        self.policy = policy
        // Settings → "Save results to" (empty means next to the original).
        if let path = UserDefaults.standard.string(forKey: PrefKey.defaultOutputFolder), !path.isEmpty,
           FileInfo.isDirectory(URL(fileURLWithPath: path)) {
            outputFolder = URL(fileURLWithPath: path)
        }
    }

    var totalInputBytes: Int64 { inputs.reduce(0) { $0 + FileInfo.size(of: $1) } }
    var allOutputFiles: [URL] { results.flatMap(\.files) }

    // MARK: Inputs

    func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let (accepted, skipped) = policy.collect(urls)
        var current = policy.allowsMultiple ? inputs : []
        var keys = Set(current.map { key(for: $0) })
        for url in accepted where !keys.contains(key(for: url)) {
            current.append(url)
            keys.insert(key(for: url))
            if !policy.allowsMultiple { break }
        }
        inputs = current
        if !accepted.isEmpty { results = [] }
        if skipped > 0 {
            notice = skipped == 1 ? "1 item was skipped because this tool can’t use it."
                                  : "\(skipped) items were skipped because this tool can’t use them."
        } else {
            notice = nil
        }
    }

    func remove(_ url: URL) {
        inputs.removeAll { $0 == url }
    }

    func move(_ url: URL, by offset: Int) {
        guard let index = inputs.firstIndex(of: url) else { return }
        let target = index + offset
        guard inputs.indices.contains(target) else { return }
        inputs.swapAt(index, target)
    }

    func clear() {
        inputs = []
        results = []
        notice = nil
    }

    /// Keeps the files, forgets the last run (to try something else with the same files).
    func clearResults() {
        guard !isRunning else { return }
        results = []
        progress = 0
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = policy.allowsMultiple
        panel.canChooseDirectories = policy.acceptsFolders || policy.expandsFolders
        panel.canChooseFiles = true
        panel.allowedContentTypes = policy.openPanelTypes
        panel.prompt = "Add"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Here"
        if panel.runModal() == .OK { outputFolder = panel.url }
    }

    private func key(for url: URL) -> String {
        policy.groupKey?(url) ?? url.standardizedFileURL.path
    }

    // MARK: Running

    /// Runs `work` once per input, up to `concurrency` at a time, off the main thread.
    func runEach(concurrency: Int = 1, _ work: @escaping EachWork) {
        guard !isRunning, !inputs.isEmpty else { return }
        let jobs = inputs
        let folder = outputFolder
        start(total: jobs.count)
        let reporters = jobs.indices.map { reporter(for: $0) }

        runTask = Task { [weak self] in
            await withTaskGroup(of: JobResult.self) { group in
                var next = 0
                func enqueue() {
                    let index = next
                    let input = jobs[index]
                    next += 1
                    let report = reporters[index]
                    group.addTask {
                        do {
                            let output = try await work(input, folder, report)
                            return JobResult(order: index, title: input.lastPathComponent, files: output.files,
                                             detail: output.detail, isError: false, source: input)
                        } catch {
                            return JobResult(order: index, title: input.lastPathComponent, files: [],
                                             detail: error.localizedDescription, isError: true)
                        }
                    }
                }
                for _ in 0..<min(max(concurrency, 1), jobs.count) { enqueue() }
                while let result = await group.next() {
                    self?.finish(result)
                    if next < jobs.count && !Task.isCancelled { enqueue() }
                }
            }
            self?.stop()
        }
    }

    /// Runs `work` once with every input (merge, zip several files, …).
    func runAll(title: String, _ work: @escaping AllWork) {
        guard !isRunning, !inputs.isEmpty else { return }
        let jobs = inputs
        let folder = outputFolder
        start(total: 1)
        let report = reporter(for: 0)

        runTask = Task { [weak self] in
            let result: JobResult
            do {
                let output = try await Task.detached(priority: .userInitiated) {
                    try await work(jobs, folder, report)
                }.value
                result = JobResult(order: 0, title: title, files: output.files, detail: output.detail, isError: false)
            } catch {
                result = JobResult(order: 0, title: title, files: [], detail: error.localizedDescription, isError: true)
            }
            self?.finish(result)
            self?.stop()
        }
    }

    func cancel() {
        runTask?.cancel()
    }

    private func start(total: Int) {
        isRunning = true
        results = []
        progress = 0
        partialProgress = [:]
        finishedCount = 0
        totalCount = max(total, 1)
    }

    private func finish(_ result: JobResult) {
        partialProgress[result.order] = nil
        finishedCount += 1
        results = (results + [result]).sorted { $0.order < $1.order }
        updateProgress()
    }

    private func stop() {
        isRunning = false
        progress = 1
        runTask = nil
    }

    private func reporter(for index: Int) -> ProgressReport {
        { [weak self] value in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                self.partialProgress[index] = min(max(value, 0), 1)
                self.updateProgress()
            }
        }
    }

    private func updateProgress() {
        let partial = partialProgress.values.reduce(0, +)
        progress = min(1, (Double(finishedCount) + partial) / Double(totalCount))
    }
}
