import AppKit

// Finder uses the two resolutions of this background for standard and Retina displays.
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600 * scale, pixelsHigh: 350 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = NSSize(width: 600, height: 350)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.setFillColor(NSColor(white: 0.96, alpha: 1).cgColor)
    ctx.fill(CGRect(origin: .zero, size: bitmap.size))
    // Let the dot field fade out under the Finder labels and instruction.
    for y in stride(from: 110, through: 350, by: 10) {
        for x in stride(from: 0, through: 600, by: 10) {
            let r: CGFloat = x % 50 == 0 && y % 50 == 0 ? 1.35 : 0.78
            let opacity = min(1, CGFloat(y - 110)/100) * 0.18
            ctx.setFillColor(NSColor.black.withAlphaComponent(opacity).cgColor)
            ctx.fillEllipse(in: CGRect(x: CGFloat(x)-r, y: CGFloat(y)-r, width: r*2, height: r*2))
        }
    }
    let ink = NSColor(white: 0.22, alpha: 1)
    ctx.setStrokeColor(ink.cgColor)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(2.5)
    ctx.move(to: CGPoint(x: 278, y: 196))
    ctx.addLine(to: CGPoint(x: 325, y: 196))
    ctx.move(to: CGPoint(x: 313, y: 208))
    ctx.addLine(to: CGPoint(x: 325, y: 196))
    ctx.addLine(to: CGPoint(x: 313, y: 184))
    ctx.strokePath()
    ctx.setFillColor(NSColor(srgbRed: 1, green: 205/255, blue: 40/255, alpha: 1).cgColor)
    ctx.fillEllipse(in: CGRect(x: 269, y: 191, width: 10, height: 10))
    let label = NSAttributedString(string: "Drag wdrive to Applications to install.", attributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: ink
    ])
    label.draw(at: CGPoint(x: (600 - label.size().width)/2, y: 39))
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 2 ? "@2x" : ""
    let file = URL(fileURLWithPath: CommandLine.arguments[1] + suffix + ".png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: file)
}
