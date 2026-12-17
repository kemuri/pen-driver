import AppKit

/// Use the app's Contact mark without its tile. macOS tints template images for the menu bar.
enum MenuBarIcon {
    static let enabled = make(enabled: true)
    static let disabled = make(enabled: false)

    private static func make(enabled: Bool) -> NSImage {
        let description = enabled ? "wdrive, pen enabled" : "wdrive, pen disabled"
        var url = Bundle.main.url(forResource: "Contact", withExtension: "svg")
        #if DEBUG
        // A bare swift run has no app bundle.
        if url == nil {
            url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("../../Resources/Contact.svg")
        }
        #endif
        guard let url, let mark = NSImage(contentsOf: url) else {
            return NSImage(systemSymbolName: enabled ? "pencil.tip" : "pencil.slash",
                           accessibilityDescription: description)!
        }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            mark.draw(in: rect)
            if !enabled, let context = NSGraphicsContext.current?.cgContext {
                let slash = [CGPoint(x: 2, y: 16), CGPoint(x: 16, y: 2)]
                context.setLineCap(.round)
                // Clear a gap on each side so the slash stays legible at menu bar size.
                context.setBlendMode(.clear)
                context.setLineWidth(4)
                context.strokeLineSegments(between: slash)
                context.setBlendMode(.normal)
                context.setStrokeColor(NSColor.black.cgColor)
                context.setLineWidth(1.6)
                context.strokeLineSegments(between: slash)
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = description
        return image
    }
}
