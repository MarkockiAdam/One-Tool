import AppKit
import Foundation
import OneToolKit
import SwiftUI

/// Web pages the app can open in the browser.
enum WebLink {
    static let feedback = URL(string: "https://give-feedback-to-adam.canny.io/one-tool")!
}

/// UserDefaults keys for Settings (⌘,).
enum PrefKey {
    static let appearance = "appearance"
    static let afterRun = "afterRun"
    static let defaultOutputFolder = "defaultOutputFolder"
    static let favourites = "favouriteTools"
    static let collapsedCategories = "collapsedCategories"
    static let recentResults = "recentResults"
    static let savedBytes = "savedBytes"
    static let hasSeenWelcome = "hasSeenWelcome"
    static let dropShelf = "dropShelf"
}

enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Match System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static var current: AppearanceChoice {
        AppearanceChoice(rawValue: UserDefaults.standard.string(forKey: PrefKey.appearance) ?? "") ?? .system
    }
}

enum AfterRunChoice: String, CaseIterable, Identifiable {
    case nothing, reveal
    var id: String { rawValue }

    var title: String {
        switch self {
        case .nothing: return "Show the results in One Tool"
        case .reveal: return "Also show them in Finder"
        }
    }
}

/// Files a run produced, kept so Home can offer them again (drag into Mail, etc.).
@MainActor
final class RecentResults: ObservableObject {
    static let shared = RecentResults()

    @Published private(set) var files: [URL]
    /// Total bytes saved by tools that make files smaller.
    @Published private(set) var savedBytes: Int64

    private static let limit = 12

    private init() {
        let defaults = UserDefaults.standard
        files = (defaults.stringArray(forKey: PrefKey.recentResults) ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        savedBytes = Int64(defaults.double(forKey: PrefKey.savedBytes))
    }

    func record(_ urls: [URL], saved: Int64 = 0) {
        guard !urls.isEmpty || saved > 0 else { return }
        var list = files
        for url in urls.reversed() {
            list.removeAll { $0 == url }
            list.insert(url, at: 0)
        }
        files = Array(list.prefix(Self.limit))
        if saved > 0 { savedBytes += saved }
        persist()
    }

    func remove(_ url: URL) {
        files.removeAll { $0 == url }
        persist()
    }

    func clear() {
        files = []
        persist()
    }

    /// Drops entries whose files were moved or deleted.
    func prune() {
        let existing = files.filter { FileManager.default.fileExists(atPath: $0.path) }
        if existing.count != files.count {
            files = existing
            persist()
        }
    }

    private func persist() {
        let defaults = UserDefaults.standard
        defaults.set(files.map(\.path), forKey: PrefKey.recentResults)
        defaults.set(Double(savedBytes), forKey: PrefKey.savedBytes)
    }
}

extension FileJobModel {
    /// Bytes saved by a finished per-file run: original size minus result size, for files that got smaller.
    func bytesSaved() -> Int64 {
        var saved: Int64 = 0
        for result in results where !result.isError && !result.files.isEmpty && inputs.indices.contains(result.order) {
            let before = FileInfo.size(of: inputs[result.order])
            let after = result.files.reduce(Int64(0)) { $0 + FileInfo.size(of: $1) }
            if after < before { saved += before - after }
        }
        return saved
    }

    /// What to do once a run has finished: remember the results and, if asked, show them in Finder.
    func finishUp(countsSavings: Bool, isAutomated: Bool) {
        let outputs = allOutputFiles
        RecentResults.shared.record(outputs, saved: countsSavings ? bytesSaved() : 0)
        let afterRun = AfterRunChoice(rawValue: UserDefaults.standard.string(forKey: PrefKey.afterRun) ?? "") ?? .nothing
        if afterRun == .reveal, !isAutomated, !outputs.isEmpty {
            NSWorkspace.shared.activateFileViewerSelecting(outputs)
        }
    }
}
