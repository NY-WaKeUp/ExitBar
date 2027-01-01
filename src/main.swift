import AppKit
import OSLog
import SwiftUI

@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
    private let item: NSStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover: NSPopover = NSPopover()
    private let state: Monitor = Monitor()
    private let log: Logger = Logger(subsystem: "app.menubartools.ExitBar", category: "status")
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: Panel(state: state))
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.imagePosition = .imageLeading
        state.changed = { [weak self] in self?.render() }
        state.tick()
        if !state.busy { state.refresh() }
        let sampler: Timer = Timer(
            timeInterval: 5, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        sampler.tolerance = 0.6
        RunLoop.main.add(sampler, forMode: .common)
        timer = sampler
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func tick() { state.tick() }
    @objc private func wake() {
        state.tick()
        state.refresh()
    }
    func applicationWillTerminate(_ notification: Notification) { state.tick() }

    private func render() {
        guard let button: NSStatusBarButton = item.button else { return }
        let color: NSColor = state.color
        let dot: NSImage = NSImage(size: NSSize(width: 12, height: 14), flipped: false) { _ in
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: 1, y: 3, width: 8, height: 8)).fill()
            return true
        }
        button.image = dot
        button.title = state.menuBarTitle
        let label: String = ["ChatGPT", state.status, state.exit?.ip ?? "", state.line.rawValue].joined(
            separator: " · ")
        button.setAccessibilityLabel(label)
        if !state.busy {
            log.info(
                "Visible \(self.item.isVisible, privacy: .public), \(self.state.status, privacy: .public), \(self.state.line.rawValue, privacy: .public)"
            )
        }
    }

    @objc private func toggle() {
        guard let button: NSStatusBarButton = item.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        state.tick()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
}

let app: NSApplication = NSApplication.shared
let delegate: Delegate = Delegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
