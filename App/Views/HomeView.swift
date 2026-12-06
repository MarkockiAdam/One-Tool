import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var droppedFiles: [URL] = []
    @State private var isTargeted = false

    private var suggestions: [ToolID] {
        guard !droppedFiles.isEmpty else { return [] }
        return ToolID.allCases.filter { tool in
            guard tool.acceptsDroppedFiles else { return false }
            let policy = tool.inputPolicy
            let accepted = policy.collect(droppedFiles).accepted
            return !accepted.isEmpty && (policy.allowsMultiple || droppedFiles.count == 1)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What do you want to do?")
                        .font(.largeTitle.weight(.bold))
                    Text("Everyday file tools in one place. Everything runs on your Mac — nothing is uploaded.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }

                quickDrop

                ForEach(ToolCategory.allCases) { category in
                    VStack(alignment: .leading, spacing: 12) {
                        Label(category.title, systemImage: category.symbol)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(category.color)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                            ForEach(category.tools) { tool in
                                ToolCard(tool: tool) { appState.open(tool) }
                            }
                        }
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 1000, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("One Tool")
    }

    private var quickDrop: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text(droppedFiles.isEmpty ? "Drop any file here" : "\(droppedFiles.count) item\(droppedFiles.count == 1 ? "" : "s") ready")
                        .font(.headline)
                    Text(droppedFiles.isEmpty ? "One Tool will suggest what you can do with it."
                                              : (suggestions.isEmpty ? "No tool can use these files yet." : "Pick a tool:"))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !droppedFiles.isEmpty {
                    Button("Clear") { droppedFiles = [] }
                }
            }
            if !suggestions.isEmpty {
                FlowButtons(tools: suggestions) { tool in appState.open(tool, with: droppedFiles) }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04)))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.3),
                              style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [7, 5]))
        )
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            FileDrop.load(providers) { droppedFiles = $0 }
            return true
        }
    }
}

private struct FlowButtons: View {
    let tools: [ToolID]
    let action: (ToolID) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(tools) { tool in
                Button { action(tool) } label: {
                    Label(tool.title, systemImage: tool.symbol)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(tool.category.color)
            }
        }
    }
}

struct ToolCard: View {
    let tool: ToolID
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                ToolIcon(tool: tool, size: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tool.title).font(.headline).foregroundStyle(.primary)
                    Text(tool.subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3, reservesSpace: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.primary.opacity(isHovered ? 0.08 : 0.04))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .accessibilityLabel(tool.title)
        .accessibilityHint(tool.subtitle)
    }
}

struct ToolIcon: View {
    let tool: ToolID
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: tool.symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.26)
                    .fill(tool.category.color.gradient)
            )
            .accessibilityHidden(true)
    }
}
