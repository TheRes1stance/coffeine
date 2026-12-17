import Cocoa

// Renders the iconset for AppIcon.icns: a white cup of coffee on a brown tile.
// Not part of the app build. To regenerate the icon (from the repository root):
//   swift Caffeine/Tools/make_icon.swift build/AppIcon.iconset
//   iconutil -c icns build/AppIcon.iconset -o Caffeine/Resources/AppIcon.icns
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = CGFloat(px) / 1024
    ctx.scaleBy(x: k, y: k)

    // body (macOS icon grid: 824pt in 1024)
    let body = NSBezierPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.36, green: 0.22, blue: 0.13, alpha: 1),
               ending: NSColor(srgbRed: 0.62, green: 0.42, blue: 0.26, alpha: 1))!.draw(in: body, angle: 90)

    NSColor.white.set()
    let cup = NSBezierPath()
    cup.move(to: NSPoint(x: 270, y: 560))
    cup.line(to: NSPoint(x: 680, y: 560))
    cup.line(to: NSPoint(x: 680, y: 440))
    cup.curve(to: NSPoint(x: 540, y: 290), controlPoint1: NSPoint(x: 680, y: 355), controlPoint2: NSPoint(x: 620, y: 290))
    cup.line(to: NSPoint(x: 410, y: 290))
    cup.curve(to: NSPoint(x: 270, y: 440), controlPoint1: NSPoint(x: 330, y: 290), controlPoint2: NSPoint(x: 270, y: 355))
    cup.close()
    cup.fill()

    let handle = NSBezierPath()
    handle.appendArc(withCenter: NSPoint(x: 678, y: 450), radius: 82, startAngle: -90, endAngle: 90)
    handle.lineWidth = 42
    handle.stroke()

    let saucer = NSBezierPath()
    saucer.move(to: NSPoint(x: 250, y: 225))
    saucer.line(to: NSPoint(x: 710, y: 225))
    saucer.lineWidth = 46
    saucer.lineCapStyle = .round
    saucer.stroke()

    for x in [370, 475, 580] as [CGFloat] {
        let steam = NSBezierPath()
        steam.move(to: NSPoint(x: x, y: 625))
        steam.curve(to: NSPoint(x: x, y: 810), controlPoint1: NSPoint(x: x - 60, y: 690), controlPoint2: NSPoint(x: x + 60, y: 745))
        steam.lineWidth = 34
        steam.lineCapStyle = .round
        steam.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    print("usage: swift make_icon.swift <out.iconset>")
    exit(1)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
