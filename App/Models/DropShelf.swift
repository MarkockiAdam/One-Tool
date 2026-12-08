import AppKit
import SwiftUI

/// The Drop Shelf: a small floating panel at the edge of the screen.
/// It appears when you start dragging files anywhere on the Mac. Drop them on it, pick what you want, drag the result out.
@MainActor
final class DropShelfController: ObservableObject {
    static let shared = DropShelfController()

    let model = FileJobModel(policy: InputPolicy(types: [.item], acceptsFolders: true, expandsFolders: false,
                                                 hint: "Drop files here"))
    @Published var activeAction: QuickAction?
    @Published var clipboardNotice: String?
    /// Set by the main window: opens these files on Home.
    var openInApp: (([URL]) -> Void)?

    private var panel: NSPanel?
    private var monitors: [Any] = []
    private var dragChangeCount = NSPasteboard(name: .drag).changeCount
    /// Shown because a drag started (so it hides again if nothing is dropped), not opened from the menu bar.
    private var shownByDrag = false

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: PrefKey.dropShelf) as? Bool ?? true
    }

    // MARK: Watching for drags

    /// Starts watching for file drags in other apps. Mouse events need no special permission.
    func start() {
        guard monitors.isEmpty else { return }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.dragMoved() }
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.dragEnded() }
        }) { monitors.append(monitor) }
    }

    private func dragMoved() {
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != dragChangeCount else { return }
        dragChangeCount = pasteboard.changeCount
        guard Self.isEnabled, panel?.isVisible != true,
              pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        else { return }
        show(byDrag: true)
    }

    private func dragEnded() {
        guard shownByDrag else { return }
        // Give a drop on the shelf a moment to arrive before deciding nothing was dropped.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.shownByDrag, self.model.inputs.isEmpty else { return }
            self.hide()
        }
    }

    // MARK: Showing and hiding

    func show(byDrag: Bool = false) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        shownByDrag = byDrag
        guard !panel.isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameTopLeftPoint(NSPoint(x: area.maxX - size.width - 16, y: area.midY + 180))
        }
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        shownByDrag = false
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                panel.orderOut(nil)
                if self?.model.isRunning == false { self?.startOver() }
            }
        })
    }

    /// Files were dropped: the shelf stays until it is closed.
    func keep() { shownByDrag = false }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: DropShelfView(controller: self, model: model))
        host.sizingOptions = .preferredContentSize
        panel.contentViewController = host
        return panel
    }

    // MARK: Running

    func run(_ action: QuickAction) {
        guard !model.isRunning, !model.inputs.isEmpty else { return }
        keep()
        activeAction = action
        clipboardNotice = nil
        if action.combinesFiles {
            model.runAll(title: action.title, action.allWork)
        } else {
            model.runEach(concurrency: 2, action.eachWork)
        }
    }

    func finished() {
        guard let action = activeAction, !model.results.isEmpty else { return }
        model.finishUp(countsSavings: action.countsSavings, isAutomated: false)
        if action.copiesToClipboard {
            let texts = model.results.filter { !$0.isError }.map(\.detail)
            if !texts.isEmpty {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(texts.joined(separator: "\n\n"), forType: .string)
                clipboardNotice = "The text is on your clipboard. Paste it with ⌘V."
            }
        }
    }

    func startOver() {
        model.clear()
        activeAction = nil
        clipboardNotice = nil
    }

    func openFilesInApp() {
        let files = model.inputs
        openInApp?(files)
        hide()
    }
}
