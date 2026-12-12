import AppKit
import OneToolKit
import SwiftUI

/// `One Tool --mcp` runs the MCP server for AI apps, with no window. Otherwise the normal app starts.
@main
enum Entry {
    static func main() {
        guard CommandLine.arguments.contains("--mcp") else { return OneToolApp.main() }
        Task {
            await MCPServer.run()
            exit(0)
        }
        dispatchMain()
    }
}

struct OneToolApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var screenshots = ScreenshotService.shared
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some Scene {
        Window("One Tool", id: "main") {
            ContentView()
                .environmentObject(appState)
                .environmentObject(screenshots)
                // One fixed size, so every screen looks the way it was designed.
                .frame(width: MainWindow.size.width, height: MainWindow.size.height)
                .background(MainWindow.Configurator())
        }
        .windowResizability(.contentSize)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Go") {
                Button("Home") { appState.selection = .home }
                    .keyboardShortcut("0", modifiers: .command)
                Button("Find a Tool…") { appState.showPalette = true }
                    .keyboardShortcut("k", modifiers: .command)
            }
            CommandGroup(replacing: .help) {
                Button("Welcome to One Tool") { appState.showWelcome = true }
                Divider()
                Button("Give Feedback or Ask for a Tool…") {
                    NSWorkspace.shared.open(URL(string: "https://give-feedback-to-adam.canny.io/one-tool")!)
                }
            }
        }

        Settings {
            SettingsView()
                .environmentObject(screenshots)
        }

        MenuBarExtra("One Tool", systemImage: "camera.viewfinder", isInserted: $showMenuBarIcon) {
            MenuBarContent()
                .environmentObject(appState)
                .environmentObject(screenshots)
        }
    }
}

/// The main window has one size. It can't be resized or made full screen.
enum MainWindow {
    /// Large and roomy. On a small screen it shrinks just enough to fit.
    static let size: CGSize = {
        let ideal = CGSize(width: 1200, height: 780)
        guard let screen = NSScreen.main?.visibleFrame.size else { return ideal }
        return CGSize(width: min(ideal.width, screen.width - 40), height: min(ideal.height, screen.height - 20))
    }()

    /// Turns off full screen and the green zoom button for the window it sits in.
    struct Configurator: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView { WindowHook() }
        func updateNSView(_ nsView: NSView, context: Context) {}

        private final class WindowHook: NSView {
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                guard let window else { return }
                window.collectionBehavior.remove(.fullScreenPrimary)
                window.collectionBehavior.insert(.fullScreenNone)
                window.standardWindowButton(.zoomButton)?.isEnabled = false
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // With the menu bar icon on, One Tool keeps naming new screenshots after the window closes.
        let showsMenuBarIcon = UserDefaults.standard.object(forKey: "showMenuBarIcon") as? Bool ?? true
        return !showsMenuBarIcon
    }

    /// Finder → Open With → One Tool: the files open on Home with the jobs that fit them.
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { DropShelfController.shared.open(urls) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        MainActor.assumeIsolated {
            AppearanceChoice.current.apply()
            // On first launch the Welcome set-up page asks for the screenshot folder, so the
            // macOS prompt appears next to an explanation instead of out of nowhere.
            let defaults = UserDefaults.standard
            if defaults.bool(forKey: PrefKey.hasSeenWelcome) || defaults.bool(forKey: "OneToolAutoRun")
                || defaults.string(forKey: "OneToolScreenshotFolder") != nil {
                ScreenshotService.shared.start()
            }
            // Not during the automated UI test, where stray drags must not open a panel.
            if !UserDefaults.standard.bool(forKey: "OneToolAutoRun") { DropShelfController.shared.start() }
            // Screenshots and the smoke test: -OneToolShelf YES opens the shelf (with -OneToolPreloadFiles in it).
            if UserDefaults.standard.bool(forKey: "OneToolShelf") {
                let files = (UserDefaults.standard.string(forKey: "OneToolShelfFiles") ?? "")
                    .split(separator: "|").map { URL(fileURLWithPath: String($0)) }
                DropShelfController.shared.model.add(files)
                DropShelfController.shared.show()
            }
            // Screenshots: -OneToolWheel YES opens the Quick Wheel for -OneToolShelfFiles.
            if UserDefaults.standard.bool(forKey: "OneToolWheel") {
                let files = (UserDefaults.standard.string(forKey: "OneToolShelfFiles") ?? "")
                    .split(separator: "|").map { URL(fileURLWithPath: String($0)) }
                DropShelfController.shared.showWheel(for: files)
            }
        }
    }
}
