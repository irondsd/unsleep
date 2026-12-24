import AppKit

@main
enum MakeIcon {
    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            let name = "icon_\(size)x\(size)"
            try renderPNG(pixels: size).write(to: output.appendingPathComponent("\(name).png"))
            try renderPNG(pixels: size * 2).write(to: output.appendingPathComponent("\(name)@2x.png"))
        }
    }

    private static func renderPNG(pixels: Int) throws -> Data {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
            throw CocoaError(.fileWriteUnknown)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let size = CGFloat(pixels)
        context.cgContext.clear(CGRect(x: 0, y: 0, width: size, height: size))
        let tile = NSRect(x: size * 0.08, y: size * 0.08, width: size * 0.84, height: size * 0.84)
        NSColor(white: 0.12, alpha: 1).setFill()
        NSBezierPath(roundedRect: tile, xRadius: size * 0.19, yRadius: size * 0.19).fill()
        UnsleepMark.draw(in: tile.insetBy(dx: size * 0.15, dy: size * 0.15), color: .white)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return png
    }
}
