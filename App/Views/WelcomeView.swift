import SwiftUI

/// Five short pages shown on first launch: the promise, how it works, what it can do,
/// time savers, and set up (where macOS permissions are asked, with the reason next to them).
/// Reopen any time from Help → Welcome to One Tool.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var screenshots: ScreenshotService
    @AppStorage(PrefKey.hasSeenWelcome) private var hasSeenWelcome = false
    @State private var page = 0
    @State private var isFinishing = false

    private let pageCount = 5
    private var isLastPage: Bool { page == pageCount - 1 }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: WelcomeIntroPage()
                case 1: WelcomeHowPage()
                case 2: WelcomeToolsPage()
                case 3: WelcomeTimeSaversPage()
                default: WelcomeSetUpPage()
                }
            }
            .id(page)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, Theme.Space.xxl)
            .padding(.top, Theme.Space.xxl)

            Hairline()
            bottomBar
        }
        .frame(width: 640, height: 560)
        .background(Theme.canvas)
        .tint(Theme.control)
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: Theme.Space.m) {
            PageDots(count: pageCount, current: page)
            Spacer()
            if !isLastPage {
                // Skip still lands on Set up, so nobody misses the permission step.
                Button("Skip") { go(to: pageCount - 1) }
                    .buttonStyle(TextLinkStyle())
                    .foregroundStyle(Theme.secondaryInk)
                    .keyboardShortcut(.cancelAction)
            }
            if page > 0 {
                Button("Back") { go(to: page - 1) }
                    .buttonStyle(QuietButtonStyle())
            }
            Button(isLastPage ? "Start using One Tool" : "Next") {
                isLastPage ? finish() : go(to: page + 1)
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            .disabled(isFinishing)
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.m)
        .background(Theme.panel)
    }

    private func go(to newPage: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { page = newPage }
    }

    private func finish() {
        Task {
            // Not asked yet: ask now, while the reason is still on screen.
            if screenshots.folderAccess == nil {
                isFinishing = true
                await screenshots.requestFolderAccess()
            }
            hasSeenWelcome = true
            dismiss()
        }
    }
}

// MARK: - Page 1: the promise

private struct WelcomeIntroPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            AppMark(size: 56)
            PageTitle(eyebrowSymbol: "hand.wave", eyebrow: "Welcome",
                      title: "One app for every file job",
                      subtitle: "Make files smaller. Change their type. Merge PDFs, trim videos, zip folders and more. 38 tools in one place.")
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                PromiseRow(symbol: "lock.shield", title: "Private", text: "Everything runs on your Mac. Nothing is uploaded.")
                PromiseRow(symbol: "doc.on.doc", title: "Safe", text: "Your original files never change. You get a new copy.")
                PromiseRow(symbol: "bolt", title: "Fast", text: "No sign-up, no waiting for uploads.")
                PromiseRow(symbol: "infinity", title: "Free", text: "Open source. No account needed.")
            }
        }
    }
}

// MARK: - Page 2: how it works, shown as a tiny moving example

private struct WelcomeHowPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            PageTitle(eyebrowSymbol: "house", eyebrow: "How it works",
                      title: "Drop, then click",
                      subtitle: "Most jobs take one drop and one click.")
            HowDemo()
            VStack(alignment: .leading, spacing: 0) {
                StepRow(number: 1, text: "Drop a file on Home, or click to choose one.")
                Hairline()
                StepRow(number: 2, text: "Click what you want, like Make smaller.")
                Hairline()
                StepRow(number: 3, text: "Drag the new file into Mail, Messages or Finder.")
            }
        }
    }
}

/// A file drops in, choices appear, one is picked, and a smaller file comes out.
/// With Reduce Motion on, it shows the finished state and does not move.
private struct HowDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Phase: CaseIterable { case empty, dropped, choices, picked, done }

    var body: some View {
        Group {
            if reduceMotion {
                scene(.done)
            } else {
                PhaseAnimator(Phase.allCases) { phase in
                    scene(phase)
                } animation: { phase in
                    switch phase {
                    case .empty: .easeOut(duration: 0.3)
                    case .dropped: .spring(duration: 0.5, bounce: 0.25).delay(0.6)
                    case .choices: .easeOut(duration: 0.35).delay(0.5)
                    case .picked: .easeInOut(duration: 0.25).delay(0.8)
                    case .done: .spring(duration: 0.5, bounce: 0.15).delay(0.4)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 132)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.stage).fill(Theme.well))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.stage).strokeBorder(Theme.hairline))
        .accessibilityElement()
        .accessibilityLabel("Example: drop a 4.2 megabyte photo, click Make smaller, and get a 1.1 megabyte copy.")
    }

    private func scene(_ phase: Phase) -> some View {
        let hasFile = phase != .empty
        let showsChoices = phase == .choices || phase == .picked || phase == .done
        let isPicked = phase == .picked || phase == .done
        return HStack(spacing: Theme.Space.l) {
            // 1. The file
            DemoFile(name: "photo.jpg", size: "4.2 MB")
                .opacity(hasFile ? 1 : 0)
                .offset(y: hasFile ? 0 : -36)
                .scaleEffect(hasFile ? 1 : 0.9)

            Image(systemName: "arrow.right")
                .foregroundStyle(Theme.secondaryInk)
                .opacity(showsChoices ? 1 : 0)

            // 2. The choices
            VStack(alignment: .leading, spacing: 6) {
                DemoChip(title: "Make smaller", symbol: "arrow.down.right.and.arrow.up.left", isPicked: isPicked)
                DemoChip(title: "Change type", symbol: "arrow.triangle.2.circlepath", isPicked: false)
                DemoChip(title: "Make a PDF", symbol: "doc.richtext", isPicked: false)
            }
            .opacity(showsChoices ? 1 : 0)
            .offset(x: showsChoices ? 0 : -10)

            Image(systemName: "arrow.right")
                .foregroundStyle(Theme.secondaryInk)
                .opacity(phase == .done ? 1 : 0)

            // 3. The result
            DemoFile(name: "photo-small.jpg", size: "1.1 MB", badge: "74% smaller")
                .opacity(phase == .done ? 1 : 0)
                .scaleEffect(phase == .done ? 1 : 0.85)
        }
        .padding(.horizontal, Theme.Space.l)
    }
}

private struct DemoFile: View {
    let name: String
    let size: String
    var badge: String? = nil

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "photo")
                .font(.system(size: 22))
                .foregroundStyle(ToolCategory.images.color)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.ink)
            Text(badge ?? size)
                .font(.system(size: 11, weight: badge == nil ? .regular : .medium))
                .foregroundStyle(badge == nil ? Theme.secondaryInk : Theme.highlight)
        }
        .fixedSize()
    }
}

private struct DemoChip: View {
    let title: String
    let symbol: String
    let isPicked: Bool

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 12, weight: isPicked ? .medium : .regular))
            .foregroundStyle(isPicked ? Theme.onControl : Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(width: 150, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control)
                .fill(isPicked ? Theme.control : Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control)
                .strokeBorder(isPicked ? Color.clear : Theme.hairline))
    }
}

// MARK: - Page 3: what it can do, and how it helps

private struct WelcomeToolsPage: View {
    private let columns = [GridItem(.flexible(), spacing: Theme.Space.xl, alignment: .top),
                           GridItem(.flexible(), spacing: Theme.Space.xl, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            PageTitle(eyebrowSymbol: "square.grid.2x2", eyebrow: "What it can do",
                      title: "Help for everyday files",
                      subtitle: "Too big to email? Wrong type? Too many files? There is a tool for that.")
            LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.l) {
                ForEach(ToolCategory.allCases) { category in
                    CategoryRow(category: category)
                }
            }
        }
    }
}

private struct CategoryRow: View {
    let category: ToolCategory

    private var helps: String {
        switch category {
        case .screenshots: return "Clear names, so you can find them. Mark up and copy text."
        case .images: return "Make photos smaller, change type, resize and crop."
        case .pdf: return "Merge, split, shrink, rotate and lock PDFs."
        case .media: return "Shrink videos, trim clips, make GIFs, save the sound."
        case .files: return "Zip and unzip. Fit a file under an email limit."
        case .utilities: return "Make and read QR codes. Check a download is whole."
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: category.symbol)
                .font(.system(size: 15))
                .foregroundStyle(category.color)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9).fill(category.color.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(category.title).fontWeight(.medium))  \(Text("\(category.tools.count) tools").foregroundStyle(Theme.secondaryInk))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.ink)
                Text(helps)
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Page 4: time savers

private struct WelcomeTimeSaversPage: View {
    @AppStorage(PrefKey.dropShelf) private var dropShelf = true
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            PageTitle(eyebrowSymbol: "sparkles", eyebrow: "Time savers",
                      title: "Get there faster",
                      subtitle: "Three shortcuts. Turn off any you don’t want.")
            VStack(alignment: .leading, spacing: 0) {
                SaverRow(symbol: "magnifyingglass", title: "Find any tool",
                         text: "Press ⌘K and type what you want, like “pdf small” or “heic”.") {
                    HStack(spacing: 4) { KeyCap(text: "⌘"); KeyCap(text: "K") }
                }
                Hairline()
                SaverRow(symbol: "tray.and.arrow.down", title: "Drop Shelf",
                         text: "Start dragging a file anywhere. A shelf slides in at the edge of the screen. Drop the file on it to work on it.") {
                    Toggle("Drop Shelf", isOn: $dropShelf).labelsHidden().toggleStyle(.switch)
                }
                Hairline()
                SaverRow(symbol: "camera.viewfinder", title: "Menu bar",
                         text: "Take screenshots and see recent ones from the menu bar, even with this window closed.") {
                    Toggle("Menu bar icon", isOn: $showMenuBarIcon).labelsHidden().toggleStyle(.switch)
                }
            }
        }
    }
}

private struct SaverRow<Trailing: View>: View {
    let symbol: String
    let title: String
    let text: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .frame(width: 22)
                .foregroundStyle(Theme.highlight)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(text)
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.l)
            trailing()
        }
        .padding(.vertical, Theme.Space.m)
    }
}

// MARK: - Page 5: set up, where permissions are asked

private struct WelcomeSetUpPage: View {
    @EnvironmentObject private var screenshots: ScreenshotService
    @State private var isAsking = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            PageTitle(eyebrowSymbol: "checkmark.shield", eyebrow: "Set up",
                      title: "Two quick choices",
                      subtitle: "macOS asks before an app can see some folders. Here is what One Tool needs, and why.")
            VStack(alignment: .leading, spacing: 0) {
                PermissionRow(
                    number: 1,
                    title: "Name your screenshots",
                    text: "One Tool reads new screenshots in your \(screenshots.folder.lastPathComponent) folder and gives them clear names. Click Allow, then OK when macOS asks.",
                    state: folderState,
                    settingsPane: "Privacy_FilesAndFolders",
                    allow: {
                        isAsking = true
                        Task { await screenshots.requestFolderAccess(); isAsking = false }
                    })
                Hairline()
                PermissionRow(
                    number: 2,
                    title: "Capture from the menu bar",
                    text: "Optional. Only needed for Capture in the menu bar. ⌘⇧4 works without it.",
                    state: screenshots.screenRecordingAllowed ? .allowed : .notAsked,
                    settingsPane: "Privacy_ScreenCapture",
                    allow: { screenshots.requestScreenRecording() })
                Hairline()
                HStack(spacing: Theme.Space.m) {
                    StepBadge(number: 3, isDone: false, isActive: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open at login")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.ink)
                        Text("Optional. Keeps screenshot names working after a restart.")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondaryInk)
                    }
                    Spacer()
                    Toggle("Open at login", isOn: Binding(get: { screenshots.launchAtLogin },
                                                          set: { screenshots.launchAtLogin = $0 }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                .padding(.vertical, Theme.Space.m)
            }
            Label("Nothing else is needed. Your files never leave this Mac.", systemImage: "lock.shield")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryInk)
        }
        // Coming back from System Settings: show the new answer.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            screenshots.refreshScreenRecording()
        }
    }

    private var folderState: PermissionRow.State {
        if isAsking { return .asking }
        switch screenshots.folderAccess {
        case true?: return .allowed
        case false?: return .denied
        case nil: return .notAsked
        }
    }
}

private struct PermissionRow: View {
    enum State { case notAsked, asking, allowed, denied }

    let number: Int
    let title: String
    let text: String
    let state: State
    let settingsPane: String
    let allow: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            StepBadge(number: number, isDone: state == .allowed, isActive: state != .allowed)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text(state == .denied ? "Not allowed yet. Turn on One Tool in System Settings." : text)
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .foregroundStyle(state == .denied ? Theme.warning : Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.l)
            trailing
        }
        .padding(.vertical, Theme.Space.m)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var trailing: some View {
        switch state {
        case .notAsked:
            Button("Allow", action: allow)
                .buttonStyle(QuietButtonStyle())
        case .asking:
            ProgressView().controlSize(.small)
        case .allowed:
            Label("Allowed", systemImage: "checkmark")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.highlight)
        case .denied:
            Button("Open Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(settingsPane)") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(QuietButtonStyle())
        }
    }
}

// MARK: - Pieces

private struct PromiseRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Image(systemName: symbol)
                .frame(width: 18)
                .foregroundStyle(Theme.highlight)
            Text("\(Text(title).fontWeight(.medium).foregroundStyle(Theme.ink))  \(Text(text).foregroundStyle(Theme.secondaryInk))")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 13))
        .accessibilityElement(children: .combine)
    }
}

private struct StepRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Text("\(number)")
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.onAccent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.accent))
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number): \(text)")
    }
}

private struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.ink)
            .frame(minWidth: 30, minHeight: 30)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Theme.accent : Theme.hairline)
                    .frame(width: index == current ? 16 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}
