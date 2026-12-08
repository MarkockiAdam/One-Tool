import SwiftUI

/// ⌘K: type what you want to do, press Return.
struct CommandPalette: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    private var matches: [ToolID] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            var list = appState.favourites
            for tool in ToolID.popular where !list.contains(tool) { list.append(tool) }
            return list
        }
        // Every word must match, so "pdf small" finds "Compress PDF" and "Fit to Size".
        let words = trimmed.split(separator: " ").map(String.init)
        return ToolID.allCases.filter { tool in words.allSatisfy { tool.matches($0) } }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.secondaryInk)
                TextField("What do you want to do?", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .focused($focused)
                    .onSubmit { open(at: highlighted) }
                    .onKeyPress(.downArrow) {
                        highlighted = min(highlighted + 1, max(matches.count - 1, 0))
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        highlighted = max(highlighted - 1, 0)
                        return .handled
                    }
            }
            .padding(Theme.Space.l)
            Hairline()
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(appState.favourites.isEmpty ? "Popular" : "Favourites and popular")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryInk)
                            .padding(.horizontal, Theme.Space.s)
                            .padding(.top, Theme.Space.s)
                    }
                    ForEach(Array(matches.enumerated()), id: \.element) { index, tool in
                        ToolRow(tool: tool, highlighted: index == highlighted) { open(tool) }
                    }
                    if matches.isEmpty {
                        Text("No tool matches “\(query)”. Try a file type like “pdf” or a job like “smaller”.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.secondaryInk)
                            .padding(Theme.Space.l)
                    }
                }
                .padding(Theme.Space.s)
            }
            .frame(height: 340)
            Hairline()
            HStack(spacing: Theme.Space.l) {
                Text("↑↓ to move").monospacedDigit()
                Text("↩ to open")
                Text("esc to close")
                Spacer()
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.secondaryInk)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, 10)
        }
        .frame(width: 540)
        .modifier(PaletteBackground())
        .onAppear { focused = true }
        .onChange(of: query) { highlighted = 0 }
        .onExitCommand { dismiss() }
    }

    private func open(at index: Int) {
        guard matches.indices.contains(index) else { return }
        open(matches[index])
    }

    private func open(_ tool: ToolID) {
        appState.open(tool)
        dismiss()
    }
}

/// Liquid Glass behind the palette on macOS 26 and later (the sheet itself is made clear); plain paper before that.
private struct PaletteBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content
                .glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.stage, style: .continuous))
                .presentationBackground(.clear)
        } else {
            content.background(Theme.canvas)
        }
    }
}
