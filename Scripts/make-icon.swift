// Render Figma's Contact symbol directly from the same vector used on the site.
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon.icns")
let source = try XMLDocument(contentsOf: URL(fileURLWithPath: "Resources/Contact.svg"))
let circles = try source.nodes(forXPath: "//*[local-name()='circle']").map { node -> CGRect in
    func value(_ key: String) -> CGFloat {
        CGFloat(Double((node as! XMLElement).attribute(forName: key)!.stringValue!)!)
    }
    let r = value("r")
    return CGRect(x: value("cx") - r, y: 56 - value("cy") - r, width: 2*r, height: 2*r)
}
precondition(circles.count == 57, "Expected the Contact vector")

func render(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 185.4, yRadius: 185.4)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -8*scale), blur: 18*scale,
                      color: NSColor.black.withAlphaComponent(0.25).cgColor)
    NSColor.white.setFill()
    body.fill()
    context.restoreGState()
    // 56-point mark on the 80-point tile from Figma.
    context.translateBy(x: 100, y: 100)
    context.scaleBy(x: 824.0 / 80, y: 824.0 / 80)
    context.translateBy(x: 12, y: 12)
    context.setFillColor(NSColor(srgbRed: 9/255, green: 9/255, blue: 9/255, alpha: 1).cgColor)
    for circle in circles { context.fillEllipse(in: circle) }
    return bitmap.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: false)
defer { try? fm.removeItem(at: iconset) }
for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try task.run()
task.waitUntilExit()
exit(task.terminationStatus)
