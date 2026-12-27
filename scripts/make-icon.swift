#!/usr/bin/env swift
// Draws the Pocket Ledger app icon and writes Resources/AppIcon.icns.
//
// Usage: swift scripts/make-icon.swift
//
// The icon is a bookbinding-green notebook cover with ruled lines and a
// spine, matching the in-app mark. Drawing it in code keeps it reproducible.

import AppKit

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
let output = root.appendingPathComponent("Resources/AppIcon.icns")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024

    // macOS icon grid: an 824pt rounded square centred in 1024.
    let tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x000000, 0.25)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    shadow.shadowBlurRadius = 24 * s
    shadow.set()
    color(0x1F5945).setFill()
    tilePath.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // Subtle top light so it doesn't read as a flat block.
    NSGradient(starting: color(0xFFFFFF, 0.10), ending: color(0xFFFFFF, 0))!.draw(in: tilePath, angle: -90)

    // Paper page
    let page = NSRect(x: 290 * s, y: 230 * s, width: 470 * s, height: 564 * s)
    color(0xFBF8F1).setFill()
    NSBezierPath(roundedRect: page, xRadius: 36 * s, yRadius: 36 * s).fill()

    // Spine on the page's left edge
    color(0x1F5945, 0.18).setFill()
    NSBezierPath(rect: NSRect(x: page.minX + 54 * s, y: page.minY, width: 6 * s, height: page.height)).fill()

    // Ruled entries: one ink line (money out) and one blue (money in)
    let lineX = page.minX + 96 * s
    let rows: [(CGFloat, CGFloat, UInt32)] = [(640, 300, 0x1D211F), (540, 250, 0x1D211F), (440, 280, 0x0E7FA8), (340, 210, 0x1D211F)]
    for (y, width, hex) in rows {
        color(hex, hex == 0x0E7FA8 ? 1 : 0.82).setFill()
        NSBezierPath(roundedRect: NSRect(x: lineX, y: y * s, width: width * s, height: 30 * s), xRadius: 15 * s, yRadius: 15 * s).fill()
    }

    // Elastic band, like a pocket notebook
    color(0xC8612A).setFill()
    NSBezierPath(rect: NSRect(x: page.maxX - 92 * s, y: page.minY - 30 * s, width: 34 * s, height: page.height + 60 * s)).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = CGFloat(base * scale)
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let data = drawIcon(size: pixels).representation(using: .png, properties: [:])!
        try data.write(to: iconset.appendingPathComponent(name))
    }
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path)")
