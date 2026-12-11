import AppKit

@main
enum MakeIcon {
    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        // ICNS bundles PNG images under four-byte tags for each size and scale.
        let representations = [
            ("icp4", 16), ("icp5", 32), ("ic07", 128), ("ic08", 256), ("ic09", 512),
            ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512), ("ic10", 1024)
        ]
        var contents = Data()
        for (tag, pixels) in representations {
            contents.append(chunk(tag, containing: try renderPNG(pixels: pixels)))
        }
        try chunk("icns", containing: contents).write(to: output)
    }

    private static func chunk(_ tag: String, containing payload: Data) -> Data {
        var result = Data(tag.utf8)
        var length = UInt32(payload.count + 8).bigEndian
        withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
        result.append(payload)
        return result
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
