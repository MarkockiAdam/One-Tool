import AppKit
import SwiftUI

/// The Drop Shelf: a small floating panel at the edge of the screen.
/// It appears when you start dragging files anywhere on the Mac. Drop them on it, pick what you want, drag the result out.
/// Hold Shift while dragging and the Quick Wheel opens under the mouse instead: drop on a choice and it runs straight away.
@MainActor
final class DropShelfController: ObservableObject {
    static let shared = DropShelfController()

    let model = FileJobModel(policy: InputPolicy(types: [.item], acceptsFolders: true, expandsFolders: false,
                                                 hint: "Drop files here"))
    @Published var activeAction: QuickAction?
    @Published var clipboardNotice: String?
    /// Set by the main window: opens these files on Home.
    var openInApp: (([URL]) -> Void)? {
        didSet {
            // Files from Finder's Open With can arrive before the window is ready.
            if let openInApp, !waitingFiles.isEmpty { openInApp(waitingFiles); waitingFiles = [] }
        }
    }
    private var waitingFiles: [URL] = []

    /// Opens files on Home: from the shelf, or from Finder's Open With.
    func open(_ urls: [URL]) {
        if let openInApp { openInApp(urls) } else { waitingFiles = urls }
    }

    private var panel: NSPanel?
    private var wheel: NSPanel?
    /// The files being dragged right now (nil when no file drag is going on).
    private var dragFiles: [URL]?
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
        guard Self.isEnabled else { return }
        let pasteboard = NSPasteboard(name: .drag)
        if pasteboard.changeCount != dragChangeCount {
            // A new drag started.
            dragChangeCount = pasteboard.changeCount
            let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
            dragFiles = urls?.isEmpty == false ? urls : nil
            if dragFiles != nil, panel?.isVisible != true { show(byDrag: true) }
        }
        // Mouse events need no permission, and reading the modifier keys doesn't either.
        if let files = dragFiles, wheel?.isVisible != true, NSEvent.modifierFlags.contains(.shift) {
            showWheel(for: files)
        }
    }

    private func dragEnded() {
        dragFiles = nil
        // The mouse-up arrives just before the drop: wait, so a drop on the wheel still lands.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.hideWheel() }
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

    // MARK: Quick Wheel

    func showWheel(for files: [URL]) {
        let actions = Array(QuickAction.suggestions(for: files).prefix(6))
        guard !actions.isEmpty else { return }
        let wheel = self.wheel ?? makeFloatingPanel(size: QuickWheelView.size)
        self.wheel = wheel
        wheel.contentViewController = NSHostingController(rootView: QuickWheelView(actions: actions) { [weak self] action, urls in
            self?.wheelDrop(action, urls: urls)
        })
        let mouse = NSEvent.mouseLocation
        let size = QuickWheelView.size
        wheel.level = .popUpMenu // above the Drop Shelf
        wheel.setFrame(NSRect(x: mouse.x - size / 2, y: mouse.y - size / 2, width: size, height: size), display: true)
        wheel.orderFrontRegardless()
    }

    func hideWheel() {
        wheel?.orderOut(nil)
    }

    /// Files dropped on a wheel choice: run it, and show the result on the shelf.
    private func wheelDrop(_ action: QuickAction, urls: [URL]) {
        hideWheel()
        guard !urls.isEmpty, !model.isRunning else { return }
        startOver()
        model.add(urls)
        show()
        run(action)
    }

    /// Files were dropped: the shelf stays until it is closed.
    func keep() { shownByDrag = false }

    private func makePanel() -> NSPanel {
        let panel = makeFloatingPanel(size: 300)
        panel.isMovableByWindowBackground = true
        let host = NSHostingController(rootView: DropShelfView(controller: self, model: model))
        host.sizingOptions = .preferredContentSize
        panel.contentViewController = host
        return panel
    }

    private func makeFloatingPanel(size: CGFloat) -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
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
