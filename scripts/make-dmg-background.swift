// Draws the background of the One Tool installer window (the .dmg) into scripts/dmg/.
// Run from the repo root:  swift scripts/make-dmg-background.swift
// The window is 660 × 400 points. scripts/release.sh puts One Tool at (180, 205) and Applications at (480, 205).
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let out = root.appendingPathComponent("scripts/dmg")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let paper = color(0xF4F1EA), ink = color(0x1E2321), secondary = color(0x5C6460)
let green = color(0x3F7A64), deep = color(0x2E4039), lit = color(0x86C2A8)
let size = CGSize(width: 660, height: 400)

func centered(_ text: String, y: CGFloat, font: NSFont, color: NSColor) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
    let height = (text as NSString).size(withAttributes: attributes).height
    (text as NSString).draw(in: CGRect(x: 0, y: y, width: size.width, height: height + 2), withAttributes: attributes)
}

/// The app's mark: four tiles on ink green, the top-left one lit.
func mark(at origin: CGPoint, side: CGFloat) {
    NSBezierPath(roundedRect: CGRect(origin: origin, size: CGSize(width: side, height: side)),
                 xRadius: side * 0.225, yRadius: side * 0.225).fill(with: deep)
    let tile = side * 0.28, gap = side * 0.063
    let start = CGPoint(x: origin.x + (side - tile * 2 - gap) / 2, y: origin.y + (side - tile * 2 - gap) / 2)
    for row in 0..<2 {
        for column in 0..<2 {
            let rect = CGRect(x: start.x + CGFloat(column) * (tile + gap), y: start.y + CGFloat(row) * (tile + gap),
                              width: tile, height: tile)
            NSBezierPath(roundedRect: rect, xRadius: tile * 0.27, yRadius: tile * 0.27)
                .fill(with: row == 0 && column == 0 ? lit : paper)
        }
    }
}

extension NSBezierPath {
    func fill(with color: NSColor) { color.setFill(); fill() }
}

func draw() {
    paper.setFill()
    CGRect(origin: .zero, size: size).fill()

    // A soft, lighter stage behind the two icons.
    let stage = NSBezierPath(roundedRect: CGRect(x: 60, y: 118, width: 540, height: 190), xRadius: 28, yRadius: 28)
    color(0xFFFFFF, 0.55).setFill()
    stage.fill()
    color(0x000000, 0.06).setStroke()
    stage.lineWidth = 1
    stage.stroke()

    // Title.
    mark(at: CGPoint(x: 330 - 11, y: 30), side: 22)
    centered("Install One Tool", y: 60, font: .systemFont(ofSize: 22, weight: .semibold), color: ink)
    centered("Drag the One Tool icon onto the Applications folder.", y: 90,
             font: .systemFont(ofSize: 13), color: secondary)

    // The arrow from the app to Applications: a gentle arc, then a rounded head.
    let arrow = NSBezierPath()
    arrow.move(to: CGPoint(x: 262, y: 200))
    arrow.curve(to: CGPoint(x: 392, y: 200), controlPoint1: CGPoint(x: 300, y: 172), controlPoint2: CGPoint(x: 354, y: 172))
    arrow.lineWidth = 3
    arrow.lineCapStyle = .round
    arrow.setLineDash([2, 9], count: 2, phase: 0)
    green.setStroke()
    arrow.stroke()
    // The head follows the curve's direction at its end, so it sits straight on the line.
    let end = CGPoint(x: 392, y: 200), control = CGPoint(x: 354, y: 172)
    let angle = atan2(end.y - control.y, end.x - control.x)
    let tip = CGPoint(x: end.x + cos(angle) * 3, y: end.y + sin(angle) * 3)
    func wing(_ turn: CGFloat) -> CGPoint {
        CGPoint(x: tip.x - cos(angle + turn) * 15, y: tip.y - sin(angle + turn) * 15)
    }
    let head = NSBezierPath()
    head.move(to: wing(0.6))
    head.line(to: tip)
    head.line(to: wing(-0.6))
    head.lineWidth = 3
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()

    // What happens next, and the promise.
    centered("Then open One Tool from your Applications folder.", y: 326,
             font: .systemFont(ofSize: 12, weight: .medium), color: ink)
    centered("Private · Everything runs on your Mac · Nothing is uploaded", y: 352,
             font: .systemFont(ofSize: 11), color: secondary)
}

func png(scale: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    // Flip, so y counts down from the top like the Finder window.
    let flipped = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
    // rep.size already maps points to pixels, so only flip here.
    context.cgContext.translateBy(x: 0, y: size.height)
    context.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = flipped
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try png(scale: 1).write(to: out.appendingPathComponent("background.png"))
try png(scale: 2).write(to: out.appendingPathComponent("background@2x.png"))
print("Wrote scripts/dmg/background.png and background@2x.png")
