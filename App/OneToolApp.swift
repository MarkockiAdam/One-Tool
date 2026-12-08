import AppKit
import SwiftUI

@main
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
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1180, height: 780)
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // With the menu bar icon on, One Tool keeps naming new screenshots after the window closes.
        let showsMenuBarIcon = UserDefaults.standard.object(forKey: "showMenuBarIcon") as? Bool ?? true
        return !showsMenuBarIcon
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
        }
    }
}
