import Foundation
import SwiftUI

enum SidebarItem: Hashable {
    case home
    case tool(ToolID)
}

/// App-wide navigation, favourites, and files handed from Home to a tool.
@MainActor
final class AppState: ObservableObject {
    @Published var selection: SidebarItem? = .home
    @Published var showPalette = false
    /// The 3-page Welcome. Shown once, on first launch (never during the automated UI test).
    @Published var showWelcome = false
    @Published private(set) var favourites: [ToolID] = []
    /// Goes up each time files are handed to Home from outside (the Drop Shelf), so Home picks them up.
    @Published private(set) var homeFilesToken = 0
    private var pendingFiles: [URL] = []
    private var autoRun = false
    /// A Home quick action the automated UI test asked for.
    private(set) var pendingQuickAction: QuickAction?
    /// True when launched by the automated UI test.
    let isAutomated: Bool

    init() {
        // Launch arguments used by the automated UI smoke test (see scripts/smoke-test.sh):
        //   -OneToolOpenTool imageCompress -OneToolPreloadFiles "/a.png|/b.png" -OneToolAutoRun YES
        //   -OneToolQuickAction underOneMB (with no tool: runs a Home quick action)
        let defaults = UserDefaults.standard
        isAutomated = defaults.bool(forKey: "OneToolAutoRun")
        if let raw = defaults.string(forKey: "OneToolOpenTool"), let tool = ToolID(rawValue: raw) {
            selection = .tool(tool)
        }
        if let files = defaults.string(forKey: "OneToolPreloadFiles"), !files.isEmpty {
            pendingFiles = files.split(separator: "|").map { URL(fileURLWithPath: String($0)) }
        }
        pendingQuickAction = defaults.string(forKey: "OneToolQuickAction").flatMap(QuickAction.init(rawValue:))
        autoRun = isAutomated
        favourites = (defaults.string(forKey: PrefKey.favourites) ?? "")
            .split(separator: ",")
            .compactMap { ToolID(rawValue: String($0)) }
        showWelcome = !isAutomated && !defaults.bool(forKey: PrefKey.hasSeenWelcome)
    }

    func open(_ tool: ToolID, with files: [URL] = []) {
        pendingFiles = files
        selection = .tool(tool)
    }

    func openHome(with files: [URL]) {
        pendingFiles = files
        selection = .home
        homeFilesToken += 1
    }

    func takePendingFiles() -> [URL] {
        defer { pendingFiles = [] }
        return pendingFiles
    }

    func takeAutoRun() -> Bool {
        defer { autoRun = false }
        return autoRun
    }

    func takeQuickAction() -> QuickAction? {
        defer { pendingQuickAction = nil }
        return pendingQuickAction
    }

    // MARK: Favourites

    func isFavourite(_ tool: ToolID) -> Bool { favourites.contains(tool) }

    func toggleFavourite(_ tool: ToolID) {
        if let index = favourites.firstIndex(of: tool) {
            favourites.remove(at: index)
        } else {
            favourites.append(tool)
        }
        UserDefaults.standard.set(favourites.map(\.rawValue).joined(separator: ","), forKey: PrefKey.favourites)
    }
}
