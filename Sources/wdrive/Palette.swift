import AppKit

/// Carbon follows the system appearance. Metal reads the current colors as it draws,
/// while AppKit and SwiftUI resolve adaptive colors for each view.
enum Palette {
    private static func color(_ rgb: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
    private static let nightPaper = color(0x090909), nightInk = color(0xE9E9E9), nightAccent = color(0xFFCD28)
    private static let dayPaper = color(0xF2F2F2), dayInk = color(0x1B1B1B), dayAccent = color(0xE59E00)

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
    // Small menu values need a darker amber on the light groups.
    static let action = adaptive(night: nightAccent, day: color(0x855300))
    static let group = adaptive(night: color(0x181818), day: color(0xE7E7E7))
    static let secondary = adaptive(night: color(0xACACAC), day: color(0x5E5E5E))
    // macOS draws white text on the selected segment in both appearances.
    static let selection = adaptive(night: color(0x474747), day: color(0x5E5E5E))
    static let connected = adaptive(night: color(0x43DC70), day: color(0x176832))
    // Blended at 80% over the grid so dots stay visible outside the mapped displays.
    static let tabletOverlay = adaptive(night: color(0x282828), day: color(0xD9D9D9))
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
