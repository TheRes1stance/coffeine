import Cocoa

// Menu bar icons: an empty cup, or a full one with steam. Template images, so macOS colors them.
func cupImage(full: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()

        let cup = NSBezierPath()
        cup.move(to: NSPoint(x: 2.75, y: 10.25))
        cup.line(to: NSPoint(x: 12.75, y: 10.25))
        cup.line(to: NSPoint(x: 12.75, y: 7))
        cup.curve(to: NSPoint(x: 9.25, y: 3.25), controlPoint1: NSPoint(x: 12.75, y: 4.9), controlPoint2: NSPoint(x: 11.2, y: 3.25))
        cup.line(to: NSPoint(x: 6.25, y: 3.25))
        cup.curve(to: NSPoint(x: 2.75, y: 7), controlPoint1: NSPoint(x: 4.3, y: 3.25), controlPoint2: NSPoint(x: 2.75, y: 4.9))
        cup.close()
        cup.lineWidth = 1.3
        cup.lineJoinStyle = .round
        if full { cup.fill() }
        cup.stroke()

        let handle = NSBezierPath()
        handle.appendArc(withCenter: NSPoint(x: 12.9, y: 7.4), radius: 2.3, startAngle: -90, endAngle: 90)
        handle.lineWidth = 1.3
        handle.stroke()

        let saucer = NSBezierPath()
        saucer.move(to: NSPoint(x: 2, y: 1.25))
        saucer.line(to: NSPoint(x: 13.5, y: 1.25))
        saucer.lineWidth = 1.3
        saucer.lineCapStyle = .round
        saucer.stroke()

        if full {
            for x in [5.25, 7.75, 10.25] as [CGFloat] {
                let steam = NSBezierPath()
                steam.move(to: NSPoint(x: x, y: 12.25))
                steam.curve(to: NSPoint(x: x, y: 16.5), controlPoint1: NSPoint(x: x - 1.4, y: 13.7),
                            controlPoint2: NSPoint(x: x + 1.4, y: 15.1))
                steam.lineWidth = 1.1
                steam.lineCapStyle = .round
                steam.stroke()
            }
        }
        return true
    }
    image.isTemplate = true
    return image
}

// Shown instead of the full cup while the lid can be closed: a takeaway cup with a lid on.
func takeawayCupImage() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()

        // the lid: a rim and the raised top
        NSBezierPath(roundedRect: NSRect(x: 3, y: 13, width: 12, height: 2.25), xRadius: 0.8, yRadius: 0.8).fill()
        NSBezierPath(roundedRect: NSRect(x: 5, y: 14.5, width: 8, height: 2.75), xRadius: 0.8, yRadius: 0.8).fill()

        // the paper cup, narrowing downwards, with a round hole for the logo
        let cup = NSBezierPath()
        cup.move(to: NSPoint(x: 5.6, y: 0.75))
        cup.line(to: NSPoint(x: 12.4, y: 0.75))
        cup.line(to: NSPoint(x: 14, y: 12))
        cup.line(to: NSPoint(x: 4, y: 12))
        cup.close()
        cup.appendOval(in: NSRect(x: 6.75, y: 4.25, width: 4.5, height: 4.5))
        cup.windingRule = .evenOdd
        cup.fill()
        return true
    }
    image.isTemplate = true
    return image
}
