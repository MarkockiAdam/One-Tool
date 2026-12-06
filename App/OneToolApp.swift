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
                .frame(minWidth: 880, minHeight: 580)
        }
        .defaultSize(width: 1120, height: 740)
        .commands {
            SidebarCommands()
            CommandGroup(replacing: .newItem) {}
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
            ScreenshotService.shared.start()
        }
    }
}
