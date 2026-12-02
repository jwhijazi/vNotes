import AppKit
import Foundation

// Dev tool: renders the vNotes app icon at every size macOS expects.
//
//   swift run vnotes-icon <output-directory>
//
// It writes an .iconset folder containing the PNGs; `iconutil` then turns
// that folder into the .icns file used by the .app bundle.

let arguments = CommandLine.arguments
guard arguments.count > 1 else {
    FileHandle.standardError.write("usage: vnotes-icon <output-directory>\n".data(using: .utf8)!)
    exit(1)
}
let outputDirectory = URL(fileURLWithPath: arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

/// macOS icons draw in a 1024x1024 canvas with the artwork inset.
func drawIcon(size: CGFloat) -> Data? {
    let scale = size / 1024.0
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size),
        pixelsHigh: Int(size),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let outer = NSBezierPath(roundedRect: rect, xRadius: 220 * scale, yRadius: 220 * scale)

    // Rounded "paper" body with a soft gradient.
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.99, green: 0.98, blue: 0.96, alpha: 1),
        NSColor(calibratedRed: 0.93, green: 0.92, blue: 0.89, alpha: 1)
    ])
    gradient?.draw(in: outer, angle: -90)

    // Folded corner.
    let fold = NSBezierPath()
    fold.move(to: NSPoint(x: 1024 * scale - 210 * scale, y: 1024 * scale - 60 * scale))
    fold.line(to: NSPoint(x: 1024 * scale - 60 * scale, y: 1024 * scale - 210 * scale))
    fold.line(to: NSPoint(x: 1024 * scale - 60 * scale, y: 1024 * scale - 60 * scale))
    fold.close()
    NSColor(calibratedWhite: 0.82, alpha: 1).setFill()
    fold.fill()

    // Text lines.
    NSColor(calibratedWhite: 0.45, alpha: 1).setFill()
    let lineWidths: [CGFloat] = [520, 440, 480, 300]
    for (index, width) in lineWidths.enumerated() {
        let y = 700 * scale - CGFloat(index) * 105 * scale
        let line = NSBezierPath(roundedRect: NSRect(x: 250 * scale, y: y, width: width * scale, height: 42 * scale),
                                xRadius: 21 * scale, yRadius: 21 * scale)
        line.fill()
    }

    // Accent bar on the left, like a notebook spine.
    let spine = NSBezierPath(roundedRect: NSRect(x: 150 * scale, y: 180 * scale, width: 62 * scale, height: 664 * scale),
                             xRadius: 31 * scale, yRadius: 31 * scale)
    NSColor(calibratedRed: 0.24, green: 0.55, blue: 0.95, alpha: 1).setFill()
    spine.fill()

    // Outline.
    NSColor(calibratedWhite: 0.55, alpha: 1).setStroke()
    outer.lineWidth = 8 * scale
    outer.stroke()

    NSGraphicsContext.restoreGraphicsState()

    return bitmap.representation(using: .png, properties: [:])
}

let sizes: [(name: String, pixels: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
]

for entry in sizes {
    guard let data = drawIcon(size: CGFloat(entry.pixels)) else { continue }
    let url = outputDirectory.appendingPathComponent("\(entry.name).png")
    try? data.write(to: url)
    print("wrote \(url.path)")
}
print("iconset ready at \(outputDirectory.path)")
