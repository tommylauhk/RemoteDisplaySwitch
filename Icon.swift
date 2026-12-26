import AppKit

// Draw each icon at its native pixel size.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let ratio = CGFloat(pixels) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: ratio, y: ratio)
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
      NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    let blue = NSColor(srgbRed: 0.08, green: 0.19, blue: 0.59, alpha: 1)
    let aqua = NSColor(srgbRed: 0.15, green: 0.86, blue: 0.89, alpha: 1)
    let base = box(100, 100, 824, 824, 188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.shadowBlurRadius = 20
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.set()
    blue.setFill()
    base.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: blue, ending: aqua)!.draw(in: base, angle: 65)
    NSColor.white.withAlphaComponent(0.55).setStroke()
    base.lineWidth = 4
    base.stroke()
    NSColor.white.withAlphaComponent(0.86).setFill()
    box(367, 444, 455, 316, 52).fill()
    blue.withAlphaComponent(0.8).setFill()
    box(396, 475, 397, 254, 26).fill()
    NSColor.white.setFill()
    box(198, 315, 487, 340, 56).fill()
    box(410, 263, 63, 80, 14).fill()
    box(307, 245, 269, 37, 18).fill()
    NSGradient(starting: blue, ending: NSColor.systemTeal)!.draw(
      in: box(231, 359, 421, 264, 28), angle: 60)
    NSColor.white.setStroke()
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 337, y: 491))
    arrow.line(to: NSPoint(x: 542, y: 491))
    arrow.move(to: NSPoint(x: 476, y: 557))
    arrow.line(to: NSPoint(x: 542, y: 491))
    arrow.line(to: NSPoint(x: 476, y: 425))
    arrow.lineWidth = 37
    arrow.lineJoinStyle = .round
    arrow.lineCapStyle = .round
    arrow.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let suffix = scale == 2 ? "@2x" : ""
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
  }
}
