import AppKit

/// Warm ink on near-black at night and on warm white by day, following the system's appearance,
/// yellow where the pointer reaches. The dots read these as they draw; views get the adaptive ones.
enum Palette {
    private static func color(_ rgb: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
    private static let nightPaper = color(0x0F0C07), nightInk = color(0xDCD8D2), nightAccent = color(0xFFCD28)
    private static let dayPaper = color(0xF5F2EC), dayInk = color(0x26221C), dayAccent = color(0xE39A00)

    static var isDay: Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua }
    static var paper: NSColor { isDay ? dayPaper : nightPaper }
    static var ink: NSColor { isDay ? dayInk : nightInk }
    static var accent: NSColor { isDay ? dayAccent : nightAccent }

    private static func adaptive(night: NSColor, day: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? day : night }
    }
    static let adaptivePaper = adaptive(night: nightPaper, day: dayPaper)
    static let adaptiveInk = adaptive(night: nightInk, day: dayInk)
    static let adaptiveAccent = adaptive(night: nightAccent, day: dayAccent)
}

extension NSWindow {
    /// Open, showing, and in the frontmost app: the only time the dots run. Any of wdrive's
    /// windows will do, so a preview keeps moving beside the panel that tunes it.
    @MainActor var isInForeground: Bool { NSApp.isActive && occlusionState.contains(.visible) }

    /// Calls `change` whenever `isInForeground` may have changed.
    @MainActor func observeForeground(_ change: @escaping @MainActor () -> Void) -> [NSObjectProtocol] {
        let sources: [(Notification.Name, Any?)] = [(NSWindow.didChangeOcclusionStateNotification, self),
                                                    (NSApplication.didBecomeActiveNotification, nil),
                                                    (NSApplication.didResignActiveNotification, nil)]
        return sources.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { _ in
                MainActor.assumeIsolated { change() }
            }
        }
    }
}
