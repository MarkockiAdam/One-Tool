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
            SidebarCommands()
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
            ScreenshotService.shared.start()
        }
    }
}
