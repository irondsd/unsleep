import AppKit

enum UnsleepMark {
    static let nearbyMenuImage = menuImage(withDot: true)
    static let awayMenuImage = menuImage(withDot: false)

    private static func menuImage(withDot: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            draw(in: bounds, color: .black, withDot: withDot)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Unsleep"
        return image
    }

    static func draw(in bounds: NSRect, color: NSColor, withDot: Bool = true) {
        let transform = AffineTransform(
            m11: bounds.width / 18, m12: 0, m21: 0, m22: bounds.height / 18,
            tX: bounds.minX, tY: bounds.minY
        )
        let moon = NSBezierPath()
        moon.move(to: NSPoint(x: 10.8, y: 16.1))
        moon.curve(to: NSPoint(x: 3.1, y: 11.8), controlPoint1: NSPoint(x: 7.5, y: 16.5), controlPoint2: NSPoint(x: 4.5, y: 14.8))
        moon.curve(to: NSPoint(x: 7.1, y: 2.4), controlPoint1: NSPoint(x: 1.4, y: 8.3), controlPoint2: NSPoint(x: 3.3, y: 4.0))
        moon.curve(to: NSPoint(x: 16.0, y: 6.0), controlPoint1: NSPoint(x: 10.4, y: 1.0), controlPoint2: NSPoint(x: 14.3, y: 2.6))
        moon.curve(to: NSPoint(x: 9.1, y: 9.0), controlPoint1: NSPoint(x: 13.0, y: 5.4), controlPoint2: NSPoint(x: 10.2, y: 6.6))
        moon.curve(to: NSPoint(x: 10.8, y: 16.1), controlPoint1: NSPoint(x: 7.9, y: 11.4), controlPoint2: NSPoint(x: 8.6, y: 14.0))
        moon.close()
        color.setFill()
        moon.transform(using: transform)
        moon.fill()
        if withDot {
            let dot = NSBezierPath(ovalIn: NSRect(x: 12, y: 10, width: 3.4, height: 3.4))
            dot.transform(using: transform)
            dot.fill()
        }
    }
}
