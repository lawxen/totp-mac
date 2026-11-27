import AppKit
import Foundation

let pixels = 1024
let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
let size = CGFloat(pixels)

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixels,
    pixelsHigh: pixels,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Could not allocate a bitmap\n", stderr)
    exit(1)
}

guard let graphics = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fputs("Could not create a graphics context\n", stderr)
    exit(1)
}

func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
    NSPoint(x: size * x, y: size * y)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
graphics.imageInterpolation = .high
graphics.cgContext.setShouldAntialias(true)

NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

// Rounded-square body with a teal-to-blue gradient.
let inset: CGFloat = 68
let bodyRect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let radius = bodyRect.width * 0.225
let body = NSBezierPath(roundedRect: bodyRect, xRadius: radius, yRadius: radius)

let gradient = NSGradient(
    starting: NSColor(srgbRed: 0.10, green: 0.78, blue: 0.78, alpha: 1),
    ending: NSColor(srgbRed: 0.02, green: 0.35, blue: 0.95, alpha: 1)
)
gradient?.draw(in: body, angle: -55)

// Soft inner edge.
let highlight = NSBezierPath(
    roundedRect: bodyRect.insetBy(dx: 16, dy: 16),
    xRadius: radius - 16,
    yRadius: radius - 16
)
NSColor.white.withAlphaComponent(0.10).setStroke()
highlight.lineWidth = 2
highlight.stroke()

// Shield outline.
let shield = NSBezierPath()
shield.move(to: point(0.50, 0.795))
shield.curve(
    to: point(0.775, 0.695),
    controlPoint1: point(0.65, 0.785),
    controlPoint2: point(0.725, 0.74)
)
shield.line(to: point(0.775, 0.475))
shield.curve(
    to: point(0.50, 0.215),
    controlPoint1: point(0.775, 0.335),
    controlPoint2: point(0.70, 0.24)
)
shield.curve(
    to: point(0.225, 0.475),
    controlPoint1: point(0.30, 0.24),
    controlPoint2: point(0.225, 0.335)
)
shield.line(to: point(0.225, 0.695))
shield.curve(
    to: point(0.50, 0.795),
    controlPoint1: point(0.275, 0.74),
    controlPoint2: point(0.35, 0.785)
)
shield.close()
shield.lineWidth = size * 0.042
shield.lineJoinStyle = .round
NSColor.white.setStroke()
shield.stroke()

// Keyhole.
let keyholeCenter = point(0.50, 0.585)
let keyholeRadius = size * 0.058
let keyhole = NSBezierPath(
    ovalIn: NSRect(
        x: keyholeCenter.x - keyholeRadius,
        y: keyholeCenter.y - keyholeRadius,
        width: keyholeRadius * 2,
        height: keyholeRadius * 2
    )
)
NSColor.white.setFill()
keyhole.fill()

let stem = NSBezierPath()
stem.move(to: point(0.466, 0.585))
stem.line(to: point(0.48, 0.455))
stem.line(to: point(0.52, 0.455))
stem.line(to: point(0.534, 0.585))
stem.close()
stem.fill()

NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Could not encode PNG\n", stderr)
    exit(1)
}

do {
    try png.write(to: URL(fileURLWithPath: outputPath))
    print("Wrote \(outputPath)")
} catch {
    fputs("Could not write \(outputPath): \(error)\n", stderr)
    exit(1)
}
