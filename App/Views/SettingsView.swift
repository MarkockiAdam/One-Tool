import AppKit
import OneToolKit
import SwiftUI

/// ⌘, — a few choices, in plain words.
struct SettingsView: View {
    @EnvironmentObject private var screenshots: ScreenshotService
    @ObservedObject private var recents = RecentResults.shared
    @AppStorage(PrefKey.appearance) private var appearance = AppearanceChoice.system.rawValue
    @AppStorage(PrefKey.afterRun) private var afterRun = AfterRunChoice.nothing.rawValue
    @AppStorage(PrefKey.defaultOutputFolder) private var outputPath = ""
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true
    @AppStorage(PrefKey.dropShelf) private var dropShelf = true
    @State private var copiedSetup = false

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .tint(Theme.ink) // menu text in ink, not the accent green
                Picker("When a job finishes", selection: $afterRun) {
                    ForEach(AfterRunChoice.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .tint(Theme.ink) // menu text in ink, not the accent green
                LabeledContent("Save results to") {
                    HStack {
                        Text(outputPath.isEmpty ? "Same folder as the original" : URL(fileURLWithPath: outputPath).lastPathComponent)
                            .foregroundStyle(Theme.secondaryInk)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("Choose…") { chooseFolder() }
                            .foregroundStyle(Theme.ink)
                        if !outputPath.isEmpty {
                            Button("Reset") { outputPath = "" }
                        }
                    }
                }
            } footer: {
                Text("Originals are never changed or overwritten. Nothing is ever uploaded.")
                    .foregroundStyle(Theme.secondaryInk)
            }

            Section("Menu bar and login") {
                Toggle("Show One Tool in the menu bar", isOn: $showMenuBarIcon)
                Toggle("Open One Tool when you log in", isOn: Binding(
                    get: { screenshots.launchAtLogin },
                    set: { screenshots.launchAtLogin = $0 }
                ))
            }

            Section {
                Toggle("Show the Drop Shelf when you drag files", isOn: $dropShelf)
            } header: {
                Text("Drop Shelf")
            } footer: {
                Text("Start dragging any file and a small shelf appears at the right of the screen. Drop the file on it, then pick what you want. Hold Shift while dragging to get the Quick Wheel under your mouse.")
                    .foregroundStyle(Theme.secondaryInk)
            }

            Section {
                Button(copiedSetup ? "Copied" : "Copy Setup for AI Apps") { copyAISetup() }
                    .foregroundStyle(Theme.ink)
            } header: {
                Text("AI apps")
            } footer: {
                Text("Lets Claude and other AI apps use One Tool on this Mac. Paste the setup into the AI app's MCP settings. Files are still never uploaded.")
                    .foregroundStyle(Theme.secondaryInk)
            }

            Section("Recent results") {
                LabeledContent("Space saved so far", value: FileInfo.formatted(recents.savedBytes))
                Button("Clear Recent Results") { recents.clear() }
                    .foregroundStyle(Theme.ink)
                    .disabled(recents.files.isEmpty)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 600)
        .tint(Theme.control)
    }

    /// The MCP setup AI apps need: start this app with `--mcp`.
    private func copyAISetup() {
        let setup: [String: Any] = ["mcpServers": ["one-tool": ["command": Bundle.main.executablePath ?? "", "args": ["--mcp"]]]]
        let data = (try? JSONSerialization.data(withJSONObject: setup, options: [.prettyPrinted, .withoutEscapingSlashes])) ?? Data()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(String(decoding: data, as: UTF8.self), forType: .string)
        copiedSetup = true
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Here"
        if panel.runModal() == .OK, let url = panel.url { outputPath = url.path }
    }
}
