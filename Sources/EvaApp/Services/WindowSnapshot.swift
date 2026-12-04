import AppKit

/// Developer aid: with `EVA_SNAPSHOT=/path/shot.png` set, Eva saves a picture of its
/// own main window every few seconds (`EVA_SNAPSHOT_EVERY`, default 4). An app can
/// always draw its own views, so this needs no screen-recording permission.
@MainActor
enum WindowSnapshot {
    /// Builds the main window's content, for a Mac whose screen is locked: macOS doesn't open
    /// the window then, so the snapshot draws the same views in a window that is never shown.
    static var makeContent: (() -> NSView)?
    private static var offscreen: NSWindow?

    static func startIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["EVA_SNAPSHOT"], !path.isEmpty else { return }
        let every = Double(environment["EVA_SNAPSHOT_EVERY"] ?? "") ?? 4
        Timer.scheduledTimer(withTimeInterval: every, repeats: true) { _ in
            MainActor.assumeIsolated { capture(to: URL(fileURLWithPath: path)) }
        }
    }

    static func capture(to url: URL) {
        // `orderedWindows` leaves out panels, so the open notch island is looked up on its own.
        // EVA_SNAPSHOT_ISLAND=1: the closed island in the notch.
        let island = ProcessInfo.processInfo.environment["EVA_SNAPSHOT_ISLAND"] != nil ? NSApp.windows.filter { $0 is IslandPanel && $0.isVisible } : []
        let notch = island + NSApp.windows.filter { $0 is QuickPanel && $0.isVisible }
        let candidates = notch + NSApp.orderedWindows.filter { $0.isVisible && $0.contentView != nil && $0.frame.width > 600 }
        // The main window, not a bot's terminal window.
        guard let main = candidates.first(where: { !$0.title.hasSuffix("Terminal") }) ?? candidates.first ?? hiddenWindow() else { return }
        let window = main.attachedSheet ?? main
        var target = window.contentView?.superview ?? window.contentView
        // EVA_SNAPSHOT_FULL=1: the whole scrolling page of the frontmost sheet, not just what fits.
        if ProcessInfo.processInfo.environment["EVA_SNAPSHOT_FULL"] != nil,
            let scroll = largestScrollView(in: window.contentView), let document = scroll.documentView
        {
            target = document
        }
        guard let view = target,
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func hiddenWindow() -> NSWindow? {
        if offscreen == nil, let makeContent {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 820), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.contentView = makeContent()
            offscreen = window
        }
        return offscreen
    }

    private static func largestScrollView(in view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        var best = view as? NSScrollView
        for child in view.subviews {
            if let found = largestScrollView(in: child), found.frame.height > (best?.frame.height ?? 0) { best = found }
        }
        return best
    }
}
