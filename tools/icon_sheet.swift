import AppKit
import Foundation

// Compose one contact sheet for tools/icon_review.sh.
//
//   swift tools/icon_sheet.swift <output.png> <Default> <Dark> <Tinted> <Clear> <32> <16>

let arguments = CommandLine.arguments
guard arguments.count >= 8 else {
    FileHandle.standardError.write(
        "usage: icon_sheet.swift <output.png> <Default> <Dark> <Tinted> <Clear> <32> <16>\n"
            .data(using: .utf8)!
    )
    exit(1)
}

let outputURL = URL(fileURLWithPath: arguments[1])
let imagePaths = Array(arguments[2...])

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: 1200,
    pixelsHigh: 700,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    FileHandle.standardError.write("error: could not create the contact sheet bitmap\n".data(using: .utf8)!)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSGraphicsContext.current?.imageInterpolation = .high

NSColor(calibratedWhite: 0.96, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 1200, height: 700).fill()

let labelAttributes: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 15, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.24, alpha: 1)
]

func drawCheckerboard(in rect: NSRect) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: rect, xRadius: 44, yRadius: 44).addClip()

    let square: CGFloat = 8
    let light = NSColor(calibratedWhite: 1.0, alpha: 1)
    let dark = NSColor(calibratedWhite: 0.90, alpha: 1)

    let columns = Int(ceil(rect.width / square))
    let rows = Int(ceil(rect.height / square))
    for row in 0..<rows {
        for column in 0..<columns {
            let color = (row + column).isMultiple(of: 2) ? light : dark
            color.setFill()
            NSRect(
                x: rect.minX + CGFloat(column) * square,
                y: rect.minY + CGFloat(row) * square,
                width: square,
                height: square
            ).fill()
        }
    }

    NSGraphicsContext.restoreGraphicsState()
}

func drawIcon(at path: String, in rect: NSRect, label: String) {
    guard let image = NSImage(contentsOfFile: path) else {
        FileHandle.standardError.write("error: could not read \(path)\n".data(using: .utf8)!)
        return
    }

    drawCheckerboard(in: rect)
    image.draw(
        in: rect,
        from: .zero,
        operation: .sourceOver,
        fraction: 1,
        respectFlipped: false,
        hints: [.interpolation: NSImageInterpolation.high]
    )

    let string = NSAttributedString(string: label, attributes: labelAttributes)
    let size = string.size()
    string.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.maxY + 10))
}

let labels = ["Default", "Dark", "Tinted", "Clear"]
let fullSize: CGFloat = 256
let topY: CGFloat = 350

for (index, path) in imagePaths.prefix(4).enumerated() {
    let x = 40 + CGFloat(index) * (fullSize + 32)
    drawIcon(
        at: path,
        in: NSRect(x: x, y: topY, width: fullSize, height: fullSize),
        label: labels[index]
    )
}

if imagePaths.count > 5 {
    let sizes: [(CGFloat, String)] = [(32, "32 px"), (16, "16 px")]
    for (index, item) in sizes.enumerated() {
        let x = 40 + CGFloat(index) * 120
        drawIcon(
            at: imagePaths[4 + index],
            in: NSRect(x: x, y: 150, width: item.0, height: item.0),
            label: item.1
        )
    }
}

NSGraphicsContext.restoreGraphicsState()

guard let data = bitmap.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("error: could not encode the contact sheet\n".data(using: .utf8)!)
    exit(1)
}

try data.write(to: outputURL)
