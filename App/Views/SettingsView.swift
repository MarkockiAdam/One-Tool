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
                Text("Start dragging any file and a small shelf appears at the right of the screen. Drop the file on it, then pick what you want.")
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

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Here"
        if panel.runModal() == .OK, let url = panel.url { outputPath = url.path }
    }
}
