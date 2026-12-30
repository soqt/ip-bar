import AppKit

// Draw at each Retina and standard resolution for iconutil.
let directory = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let factor = CGFloat(pixels) / 100
        NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
        let tile = NSBezierPath(roundedRect: NSRect(x: 9, y: 9, width: 82, height: 82),
                                xRadius: 19, yRadius: 19)
        NSGradient(starting: NSColor(srgbRed: 0.05, green: 0.73, blue: 0.83, alpha: 1),
                   ending: NSColor(srgbRed: 0.12, green: 0.24, blue: 0.76, alpha: 1))!
            .draw(in: tile, angle: -68)
        NSColor.white.setStroke()
        for width in [54, 24] {
            let ring = NSBezierPath(ovalIn: NSRect(x: 50 - width / 2, y: 23, width: width, height: 54))
            ring.lineWidth = 4
            ring.stroke()
        }
        let line = NSBezierPath()
        line.move(to: NSPoint(x: 24, y: 50))
        line.line(to: NSPoint(x: 76, y: 50))
        line.lineWidth = 4
        line.stroke()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: 53, y: 41, width: 18, height: 18)).fill()
        NSColor(srgbRed: 0.06, green: 0.37, blue: 0.78, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 57, y: 45, width: 10, height: 10)).fill()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}
