// Draws the One Tool app icon and writes every size into App/Assets.xcassets/AppIcon.appiconset.
// Run from the repo root:  swift scripts/make-icon.swift
// The design matches the sidebar mark: four paper tiles on ink green, one tile lit in the accent green.
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconSet = root.appendingPathComponent("App/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Draws the icon on a 1024 × 1024 canvas (Apple's macOS grid: an 824 pt body with a 100 pt margin).
func drawIcon(in ctx: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Soft shadow under the body.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.30))
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(0x2E4039))
    ctx.fillPath()
    ctx.restoreGState()

    // Ink-green body with a gentle top-to-bottom gradient.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: [color(0x3A5248), color(0x22302A)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // A thin light edge along the top, like paper catching light.
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    ctx.setStrokeColor(color(0xFFFFFF, 0.10))
    ctx.setLineWidth(4)
    ctx.strokePath()
    ctx.restoreGState()

    // Four tiles in a 2 × 2 grid. The top-left one is lit: "one" tool for the job.
    let tile: CGFloat = 232
    let gap: CGFloat = 52
    let grid = tile * 2 + gap
    let origin = CGPoint(x: (1024 - grid) / 2, y: (1024 - grid) / 2)
    for row in 0..<2 {
        for column in 0..<2 {
            let rect = CGRect(x: origin.x + CGFloat(column) * (tile + gap),
                              y: origin.y + CGFloat(row) * (tile + gap),
                              width: tile, height: tile)
            let isLit = row == 1 && column == 0 // CoreGraphics y goes up, so row 1 is the top row.
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 14, color: color(0x000000, 0.22))
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 62, cornerHeight: 62, transform: nil))
            ctx.setFillColor(isLit ? color(0x86C2A8) : color(0xF4F1EA))
            ctx.fillPath()
            ctx.restoreGState()
        }
    }
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    let ctx = context.cgContext
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    drawIcon(in: ctx)
    context.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

// macOS needs 16, 32, 128, 256 and 512 pt, each at 1x and 2x.
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png(size: pixels).write(to: iconSet.appendingPathComponent(name))
        images.append(["size": "\(points)x\(points)", "idiom": "mac", "filename": name, "scale": "\(scale)x"])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: iconSet.appendingPathComponent("Contents.json"))
try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#
    .write(to: root.appendingPathComponent("App/Assets.xcassets/Contents.json"), atomically: true, encoding: .utf8)

// A copy for the website (favicon and page header).
try png(size: 256).write(to: root.appendingPathComponent("docs/icon.png"))
print("Wrote \(images.count) icon sizes to \(iconSet.path) and docs/icon.png")
