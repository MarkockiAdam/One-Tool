import AppKit
import OneToolKit
import SwiftUI

// Tools that tidy the files you already have: Batch Rename and Find Duplicates.

// MARK: - Batch Rename

struct BatchRenameView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case number = "Name and number", replace = "Swap words", add = "Add words", date = "Add the date"
        var id: String { rawValue }
    }

    enum Order: String, CaseIterable, Identifiable {
        case added = "As added", name = "Name", date = "Oldest first"
        var id: String { rawValue }
    }

    @StateObject private var model = FileJobModel(policy: ToolID.batchRename.inputPolicy)
    @EnvironmentObject private var appState: AppState
    @State private var mode: Mode = .number
    @State private var order: Order = .name
    @State private var newName = ""
    @State private var start = 1
    @State private var find = ""
    @State private var with = ""
    @State private var before = ""
    @State private var after = ""
    @State private var plan: [RenameItem] = []
    @State private var done: [RenameItem] = []
    @State private var message: String?
    @State private var problem: String?
    @State private var isWorking = false

    private static let shownRows = 12

    private var rule: RenameRule {
        switch mode {
        case .number:
            // No name yet: nothing changes, so a quick click can't turn every file into just a number.
            let name = newName.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? .add(before: "", after: "") : .numbered(name: name, start: start)
        case .replace: return .replace(find: find, with: with)
        case .add: return .add(before: before, after: after)
        case .date: return .date
        }
    }

    /// Everything the new names depend on.
    private struct Recipe: Equatable {
        let files: [URL], rule: RenameRule, order: Order
    }

    private var changes: Int { plan.filter(\.changes).count }
    private var hasFiles: Bool { !model.inputs.isEmpty }

    var body: some View {
        ToolPage {
            ToolHeader(tool: .batchRename)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StepHeading(number: 1, title: hasFiles ? "Your files" : "Add your files", isDone: hasFiles)
                FilesArea(model: model)
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StepHeading(number: 2, title: "Choose the new names", isDone: changes > 0, isActive: hasFiles)
                if hasFiles { options } else { StepHint(text: "Your choices show here once you add files.") }
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StepHeading(number: 3, title: hasFiles ? "Check, then click Rename" : "Click Rename",
                            isDone: !done.isEmpty, isActive: hasFiles)
                outcome
                if hasFiles {
                    preview
                } else if done.isEmpty && message == nil {
                    StepHint(text: "Only the names change, never what is inside the files. You can undo it.")
                }
            }
        } bar: {
            BottomBar {
                Text(hasFiles ? "\(changes) of \(plan.count) name\(plan.count == 1 ? "" : "s") will change."
                              : "Add files to start. You can undo until you leave this screen.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                Spacer()
                Button(isWorking ? "Working…" : "Rename") { rename() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(changes == 0 || isWorking)
            }
        }
        .navigationTitle(ToolID.batchRename.title)
        .onAppear {
            model.add(appState.takePendingFiles())
            if appState.takeAutoRun(), hasFiles {
                newName = "Renamed"
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { rename() }
            }
        }
        .onChange(of: Recipe(files: model.inputs, rule: rule, order: order), initial: true) { old, new in
            if !new.files.isEmpty, old.files != new.files { done = []; message = nil }
            problem = nil
            plan = new.files.isEmpty ? [] : FileRenamer.plan(sorted(new.files), rule: new.rule)
        }
    }

    @ViewBuilder private var options: some View {
        Picker("How", selection: $mode) {
            ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        switch mode {
        case .number:
            HStack(spacing: Theme.Space.m) {
                field("New name", text: $newName, prompt: "For example: Holiday")
                Stepper("Start at \(start)", value: $start, in: 0...99_999)
                    .fixedSize()
            }
            Picker("Number them by", selection: $order) {
                ForEach(Order.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
        case .replace:
            HStack(spacing: Theme.Space.m) {
                field("Find", text: $find, prompt: "For example: IMG_")
                Image(systemName: "arrow.right").foregroundStyle(Theme.secondaryInk)
                field("Swap it for", text: $with, prompt: "Leave empty to remove it")
            }
        case .add:
            HStack(spacing: Theme.Space.m) {
                field("Put in front", text: $before, prompt: "Put in front")
                field("Put at the end", text: $after, prompt: "Put at the end")
            }
            Text("Type a space too, if you want one between the words.")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .date:
            Text("Puts the day each file was made in front, like “2026-12-12 Report”. Then your files sort by date.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        TextField(title, text: text, prompt: Text(prompt))
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .frame(maxWidth: 240)
            .accessibilityLabel(title)
    }

    @ViewBuilder private var outcome: some View {
        if let problem {
            Label(problem, systemImage: "exclamationmark.triangle")
                .font(.system(size: 13))
                .foregroundStyle(Theme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let message {
            HStack(spacing: Theme.Space.m) {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.highlight)
                Spacer()
                if !done.isEmpty {
                    Button("Undo") { undo() }
                        .keyboardShortcut("z", modifiers: .command)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(done.map(\.to)) }
                }
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(isWorking)
        }
    }

    private var preview: some View {
        VStack(spacing: 0) {
            ForEach(plan.prefix(Self.shownRows)) { item in
                HStack(spacing: Theme.Space.m) {
                    Text(item.from.lastPathComponent)
                        .foregroundStyle(Theme.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryInk)
                    Text(item.changes ? item.to.lastPathComponent : "stays the same")
                        .foregroundStyle(item.changes ? Theme.ink : Theme.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 13))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.vertical, 7)
                .accessibilityElement(children: .combine)
                Hairline()
            }
            if plan.count > Self.shownRows {
                Text("and \(plan.count - Self.shownRows) more")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 7)
            }
        }
    }

    private func sorted(_ files: [URL]) -> [URL] {
        guard mode == .number else { return files }
        switch order {
        case .added: return files
        case .name:
            return files.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        case .date:
            return files.map { ($0, (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantFuture) }
                .sorted { $0.1 < $1.1 }
                .map(\.0)
        }
    }

    private func rename() {
        guard changes > 0, !isWorking else { return }
        let items = plan
        isWorking = true
        problem = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try FileRenamer.apply(items) } }.value
            isWorking = false
            switch result {
            case .success(let changed):
                done = changed
                message = "Done. \(changed.count) file\(changed.count == 1 ? " has a new name" : "s have new names")."
                RecentResults.shared.record(Array(changed.map(\.to).prefix(12)))
                model.clear()
            case .failure(let error):
                problem = error.localizedDescription
            }
        }
    }

    private func undo() {
        let items = done
        isWorking = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try FileRenamer.undo(items) } }.value
            isWorking = false
            switch result {
            case .success:
                done = []
                message = "The old names are back."
            case .failure(let error):
                problem = error.localizedDescription
            }
        }
    }
}

// MARK: - Find Duplicates

struct FindDuplicatesView: View {
    @StateObject private var model = FileJobModel(policy: ToolID.findDuplicates.inputPolicy)
    @EnvironmentObject private var appState: AppState
    @State private var isTargeted = false
    @State private var groups: [DuplicateGroup] = []
    /// The copies that go to the Bin.
    @State private var ticked: Set<URL> = []
    @State private var progress: Double?
    @State private var isMoving = false
    @State private var message: String?
    @State private var problem: String?
    @State private var task: Task<Void, Never>?

    private var hasFiles: Bool { !model.inputs.isEmpty }
    private var isBusy: Bool { progress != nil || isMoving }
    private var tickedBytes: Int64 {
        groups.reduce(0) { total, group in total + group.bytes * Int64(group.files.filter(ticked.contains).count) }
    }

    var body: some View {
        ToolPage {
            ToolHeader(tool: .findDuplicates)
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StepHeading(number: 1, title: hasFiles ? "Where to look" : "Add a folder", isDone: hasFiles)
                places
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StepHeading(number: 2, title: "Click Find Duplicates", isDone: !groups.isEmpty || message != nil, isActive: hasFiles)
                if let progress {
                    HStack(spacing: Theme.Space.m) {
                        ProgressView(value: progress).frame(maxWidth: 320)
                        Text("Comparing files…")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    .padding(.leading, 30)
                } else {
                    StepHint(text: "Finds files that are exactly the same inside, even with different names. Photos that only look alike are not counted.")
                }
            }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                StepHeading(number: 3, title: "Choose which copies go to the Bin", isActive: !groups.isEmpty)
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let message {
                    Label(message, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.highlight)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if groups.isEmpty {
                    if message == nil && problem == nil {
                        StepHint(text: "Nothing moves until you say so. One copy of each file always stays.")
                    }
                } else {
                    Text("Ticked copies go to the Bin. The oldest one is kept, unless you change it.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    LazyVStack(alignment: .leading, spacing: Theme.Space.l) {
                        ForEach(groups) { groupView($0) }
                    }
                }
            }
        } bar: {
            BottomBar {
                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryInk)
                    .monospacedDigit()
                Spacer()
                if progress != nil {
                    Button("Stop") { task?.cancel() }
                        .buttonStyle(QuietButtonStyle())
                } else if groups.isEmpty {
                    Button("Find Duplicates") { search() }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!hasFiles || isBusy)
                } else {
                    Button("Search Again") { search() }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(isBusy)
                    Button(isMoving ? "Working…" : "Move \(ticked.count) to Bin") { moveToBin() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(ticked.isEmpty || isBusy)
                }
            }
        }
        .navigationTitle(ToolID.findDuplicates.title)
        .onAppear {
            model.add(appState.takePendingFiles())
            if appState.takeAutoRun(), hasFiles {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { search() }
            }
        }
        .onDisappear { task?.cancel() }
        .onChange(of: model.inputs) {
            task?.cancel()
            groups = []
            ticked = []
            message = nil
            problem = nil
        }
    }

    private var summary: String {
        if !hasFiles { return "Add a folder to start." }
        if groups.isEmpty { return "\(model.inputs.count) place\(model.inputs.count == 1 ? "" : "s") to look in." }
        return "\(ticked.count) cop\(ticked.count == 1 ? "y" : "ies") ticked · \(FileInfo.formatted(tickedBytes))"
    }

    /// Like the usual files area, but without sizes: adding up a huge folder would freeze the window.
    private var places: some View {
        DropWell(isTargeted: isTargeted, dashed: !hasFiles, onChoose: hasFiles ? nil : { model.chooseFiles() }) {
            if hasFiles {
                VStack(spacing: 0) {
                    ForEach(model.inputs, id: \.self) { url in
                        HStack(spacing: Theme.Space.m) {
                            Image(systemName: FileInfo.isDirectory(url) ? "folder" : "doc")
                                .foregroundStyle(Theme.secondaryInk)
                                .frame(width: 20)
                            Text(url.lastPathComponent)
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button { model.remove(url) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.secondaryInk)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(url.lastPathComponent)")
                        }
                        .padding(.horizontal, Theme.Space.m)
                        .padding(.vertical, 9)
                        Hairline()
                    }
                    HStack {
                        Button { model.chooseFiles() } label: { Label("Add More…", systemImage: "plus") }
                            .buttonStyle(QuietButtonStyle())
                        Spacer()
                        Button("Remove All") { model.clear() }
                            .buttonStyle(TextLinkStyle())
                    }
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.vertical, 10)
                }
                .disabled(isBusy)
            } else {
                VStack(spacing: Theme.Space.m) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Theme.secondaryInk)
                    Text(model.policy.hint)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.ink)
                    Button("Choose Folder…") { model.chooseFiles() }
                        .buttonStyle(QuietButtonStyle())
                        .keyboardShortcut("o", modifiers: .command)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            guard !isBusy else { return false }
            FileDrop.load(providers) { model.add($0) }
            return true
        }
    }

    private func groupView(_ group: DuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "\(group.files.count) the same · \(FileInfo.formatted(group.bytes)) each")
            ForEach(group.files, id: \.self) { file in
                let isTicked = ticked.contains(file)
                // One copy always stays: the last one without a tick can't be ticked.
                let isLastKept = !isTicked && group.files.filter { !ticked.contains($0) }.count == 1
                HStack(spacing: Theme.Space.m) {
                    Toggle(isOn: Binding(get: { isTicked }, set: { on in
                        if on { ticked.insert(file) } else { ticked.remove(file) }
                    })) { EmptyView() }
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .disabled(isLastKept || isBusy)
                        .help(isLastKept ? "One copy always stays. To bin this one, untick another first." : "")
                        .accessibilityLabel("Move \(file.lastPathComponent) to the Bin")
                    FileThumbnail(url: file, side: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(file.lastPathComponent)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.ink)
                        Text((file.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    .lineLimit(1)
                    .truncationMode(.middle)
                    Spacer(minLength: Theme.Space.s)
                    Text(isTicked ? "To the Bin" : "Keep")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isTicked ? Theme.secondaryInk : Theme.highlight)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                        .buttonStyle(TextLinkStyle())
                        .font(.system(size: 12))
                }
                .padding(.vertical, 7)
            }
        }
    }

    private func search() {
        guard hasFiles, !isBusy else { return }
        let roots = model.inputs
        groups = []
        ticked = []
        message = nil
        problem = nil
        progress = 0
        task = Task {
            let work = Task.detached(priority: .userInitiated) {
                try DuplicateFinder.find(in: roots) { value in
                    Task { @MainActor in if progress != nil { progress = max(progress ?? 0, value) } }
                }
            }
            do {
                let found = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
                progress = nil
                guard model.inputs == roots else { return }
                groups = found
                ticked = Set(found.flatMap { $0.files.dropFirst() })
                if found.isEmpty { message = "No duplicates. Every file is different." }
            } catch {
                progress = nil
                if model.inputs == roots { problem = "Stopped. Nothing was moved." }
            }
        }
    }

    private func moveToBin() {
        guard !ticked.isEmpty, !isBusy else { return }
        let jobs = groups.compactMap { group -> (copies: [URL], keep: URL, bytes: Int64)? in
            guard let keep = group.files.first(where: { !ticked.contains($0) }) else { return nil }
            return (group.files.filter(ticked.contains), keep, group.bytes)
        }
        isMoving = true
        message = nil
        problem = nil
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> (moved: Set<URL>, skipped: Int, bytes: Int64) in
                var moved = Set<URL>(), skipped = 0, bytes: Int64 = 0
                for job in jobs where !job.copies.isEmpty {
                    let outcome = DuplicateFinder.moveToBin(job.copies, keeping: job.keep)
                    moved.formUnion(outcome.moved)
                    skipped += outcome.skipped.count
                    bytes += job.bytes * Int64(outcome.moved.count)
                }
                return (moved, skipped, bytes)
            }.value
            isMoving = false
            groups = groups.compactMap { group in
                let left = group.files.filter { !result.moved.contains($0) }
                return left.count > 1 ? DuplicateGroup(files: left, bytes: group.bytes) : nil
            }
            ticked.subtract(result.moved)
            if !result.moved.isEmpty {
                message = "Done. \(result.moved.count) cop\(result.moved.count == 1 ? "y is" : "ies are") in the Bin. Empty the Bin to get \(FileInfo.formatted(result.bytes)) back."
            }
            if result.skipped > 0 {
                problem = "\(result.skipped) file\(result.skipped == 1 ? " was" : "s were") left alone. \(result.skipped == 1 ? "It" : "They") changed since the search, or can’t be moved."
            }
        }
    }
}
