import AppKit
import SwiftUI

@main
struct WDriveApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model: AppModel

    init() {
        if CommandLine.arguments.contains("--list-tablets") { Diagnostics.listTablets() }
        let model = AppModel(preview: Snapshot.path != nil)
        _model = State(initialValue: model)
        SettingsWindow.shared.model = model
        #if !WDRIVE_RELEASE
        DotTuningWindow.shared.model = model
        #endif
    }

    var body: some Scene {
        MenuBarExtra(isInserted: $model.settings.showMenuBarIcon) {
            MenuContent(model: model)
        } label: {
            Image(systemName: model.settings.enabled ? "pencil.tip" : "pencil.slash")
        }
    }
}

private struct MenuContent: View {
    @Bindable var model: AppModel

    var body: some View {
        Button("Settings…") { SettingsWindow.shared.show() }
            .keyboardShortcut(",")
        Toggle("Pen Enabled", isOn: $model.settings.enabled)
        Divider()
        Button("Quit wdrive") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let path = Snapshot.path {
            Snapshot.write(to: path)
        } else if !Self.launchedAsLoginItem {
            SettingsWindow.shared.show()
        }
    }

    /// Launching the app again while it runs (Finder, Spotlight) brings up the window.
    /// This is the way back in when the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        SettingsWindow.shared.show()
        return false
    }

    /// Started by macOS at login: stay out of the way.
    private static var launchedAsLoginItem: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }
}

/// The settings window: one page, with the dot grid on the tablet.
/// wdrive is a menu bar app; while one of its windows is open it also shows in the Dock and
/// app switcher, like System Settings.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    var model: AppModel!
    private var window: NSWindow?

    private override init() {}

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        let opening = !window.isVisible
        AppWindows.bringForward(window)
        // Opens with nothing focused: macOS would ring the first control (Tab still moves focus).
        if opening { window.makeFirstResponder(nil) }
    }

    static let defaultSize = NSSize(width: SettingsLayout.width, height: SettingsLayout.height)

    func makeWindow() -> NSWindow {
        let host = NSHostingView(rootView: CompactSettingsView(model: model))
        host.sizingOptions = []
        let size = Self.defaultSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        AppWindows.applyChrome(window)
        CompactTitlebar.install(in: window)
        window.title = "wdrive"
        window.contentView = host
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width: size.width, height: 420)
        let model = model!
        _ = window.observeForeground { [weak window] in
            model.setLiveUpdates(window?.isInForeground == true, for: "settings")
        }
        let autosave = "DotSettingsPanel"
        if !window.setFrameUsingName(autosave) { window.center() }
        window.setFrameAutosaveName(autosave)
        self.window = window
        return window
    }

    func windowWillClose(_ notification: Notification) {
        AppWindows.didClose(window)
    }
}

enum AppWindows {
    /// Shows a window in front of every other app's, wholly on its screen. Asked from the menu
    /// bar, `activate()` alone is only a request the frontmost app can turn down, which leaves
    /// the window behind that app's.
    @MainActor static func bringForward(_ window: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        fitOnScreen(window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        // The menu that asked is still closing, and the new activation policy takes a turn of the
        // run loop to apply: activate again once both have.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    /// Moves a window onto its screen's visible area, smaller if it has to be: a frame saved on a
    /// bigger or since-unplugged display would leave it partly off.
    @MainActor private static func fitOnScreen(_ window: NSWindow) {
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        var f = window.frame
        let min = window.frameRect(forContentRect: NSRect(origin: .zero, size: window.contentMinSize)).size
        f.size.width = Swift.min(f.width, Swift.max(visible.width, min.width))
        f.size.height = Swift.min(f.height, Swift.max(visible.height, min.height))
        f.origin.x = Swift.min(Swift.max(f.minX, visible.minX), visible.maxX - f.width)
        f.origin.y = Swift.min(Swift.max(f.minY, visible.minY), visible.maxY - f.height)
        if f != window.frame { window.setFrame(f, display: false) }
    }

    /// The content runs under a transparent title bar; the view draws the window's material and
    /// rounded corners itself. An empty toolbar puts the window buttons where macOS puts them in
    /// windows with a toolbar, clear of those corners.
    @MainActor static func applyChrome(_ window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        window.isOpaque = false
        window.backgroundColor = .clear
    }

    /// From the window's top edge to the middle of its buttons, for lining up a header with them.
    static let buttonCenterY: CGFloat = 26

    /// Back to a menu bar app once the last window closes.
    @MainActor static func didClose(_ closing: NSWindow?) {
        let othersOpen = NSApp.windows.contains { $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) }
        if !othersOpen { NSApp.setActivationPolicy(.accessory) }
    }
}

/// `--snapshot <file.png> [--dots-panel | --tuning] [--width <points>]
/// [--height <points>] [--dark]`: renders the settings window, the full-screen dots' panel or (in
/// development builds) the dot tuning window with sample data and quits.
enum Snapshot {
    static var path: String? { argument("--snapshot") }

    private static func argument(_ name: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    @MainActor static func write(to path: String) {
        let args = CommandLine.arguments
        var window = SettingsWindow.shared.makeWindow()
        var size = SettingsWindow.defaultSize
        if args.contains("--dots-panel") {
            window = DotsFullScreen.shared.makePanel()
            size = window.frame.size
        }
        #if !WDRIVE_RELEASE
        if args.contains("--tuning") {
            window = DotTuningWindow.shared.makeWindow()
            size = NSSize(width: 340, height: 640)
        }
        #endif
        // The landscapes read the app's.
        NSApp.appearance = NSAppearance(named: args.contains("--dark") ? .darkAqua : .aqua)
        window.setFrameAutosaveName("")
        window.setContentSize(NSSize(width: Double(argument("--width") ?? "") ?? size.width,
                                     height: Double(argument("--height") ?? "") ?? size.height))
        if !args.contains("--onscreen") { window.setFrameOrigin(NSPoint(x: -4000, y: 0)) }
        window.orderFrontRegardless()
        // On screen it's the active window, with accent colours.
        if args.contains("--onscreen") {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKey()
            window.makeFirstResponder(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let view = window.contentView!.superview!
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            exit(0)
        }
    }
}

enum Diagnostics {
    /// `--list-tablets`: enumerates supported tablets without opening them, prints, and quits.
    static func listTablets() -> Never {
        let driver = TabletDriver()
        var found: [TabletInfo] = []
        driver.onTabletsChanged = { found = $0 }
        driver.start()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        print(found.isEmpty ? "No supported tablet found." : found.map {
            String(format: "%@ — %.1f × %.1f mm", $0.name, $0.widthMM, $0.heightMM)
        }.joined(separator: "\n"))
        print("Real-time HID thread: \(Realtime.lastResult == KERN_SUCCESS ? "yes" : "no (\(Realtime.lastResult))")")
        exit(0)
    }
}
