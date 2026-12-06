import Foundation
import SwiftUI

enum SidebarItem: Hashable {
    case home
    case tool(ToolID)
}

/// App-wide navigation plus files handed from the home screen to a tool.
@MainActor
final class AppState: ObservableObject {
    @Published var selection: SidebarItem? = .home
    private var pendingFiles: [URL] = []
    private var autoRun = false
    /// True when launched by the automated UI test.
    let isAutomated: Bool

    init() {
        // Launch arguments used by the automated UI smoke test (see scripts/smoke-test.sh):
        //   -OneToolOpenTool imageCompress -OneToolPreloadFiles "/a.png|/b.png" -OneToolAutoRun YES
        let defaults = UserDefaults.standard
        isAutomated = defaults.bool(forKey: "OneToolAutoRun")
        if let raw = defaults.string(forKey: "OneToolOpenTool"), let tool = ToolID(rawValue: raw) {
            selection = .tool(tool)
        }
        if let files = defaults.string(forKey: "OneToolPreloadFiles"), !files.isEmpty {
            pendingFiles = files.split(separator: "|").map { URL(fileURLWithPath: String($0)) }
        }
        autoRun = isAutomated
    }

    func open(_ tool: ToolID, with files: [URL] = []) {
        pendingFiles = files
        selection = .tool(tool)
    }

    func takePendingFiles() -> [URL] {
        defer { pendingFiles = [] }
        return pendingFiles
    }

    func takeAutoRun() -> Bool {
        defer { autoRun = false }
        return autoRun
    }
}
