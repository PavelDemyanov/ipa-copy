// Рисует иконку приложения: swift Scripts/make-icon.swift
import AppKit

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // Подложка по сетке Apple: 824 из 1024, тень снизу
    let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3); shadow.shadowBlurRadius = 24; shadow.shadowOffset = NSSize(width: 0, height: -12)
    NSGraphicsContext.saveGraphicsState(); shadow.set(); NSColor.black.setFill(); plate.fill(); NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.56, blue: 1, alpha: 1), ending: NSColor(srgbRed: 0.16, green: 0.22, blue: 0.78, alpha: 1))!.draw(in: plate, angle: -90)

    func phone(_ x: CGFloat, _ y: CGFloat, alpha: CGFloat) -> NSBezierPath {
        let body = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 268, height: 500), xRadius: 58, yRadius: 58)
        NSColor.white.withAlphaComponent(alpha).setFill(); body.fill()
        return body
    }
    func screen(_ x: CGFloat, _ y: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: x + 22, y: y + 22, width: 224, height: 456), xRadius: 40, yRadius: 40) }
    func tiles(_ x: CGFloat, _ y: CGFloat, filled: Int, color: NSColor) {
        for index in 0..<6 {
            let tile = NSBezierPath(roundedRect: NSRect(x: x + 52 + CGFloat(index % 2) * 90, y: y + 320 - CGFloat(index / 2) * 92, width: 74, height: 74), xRadius: 19, yRadius: 19)
            color.withAlphaComponent(index < filled ? 1 : 0.22).setFill(); tile.fill()
        }
    }
    let ink = NSColor(srgbRed: 0.17, green: 0.32, blue: 0.88, alpha: 1)
    _ = phone(196, 262, alpha: 0.55)
    NSColor(srgbRed: 0.13, green: 0.27, blue: 0.78, alpha: 0.55).setFill(); screen(196, 262).fill()
    tiles(196, 262, filled: 6, color: .white.withAlphaComponent(0.8))
    _ = phone(560, 262, alpha: 1)
    NSColor(srgbRed: 0.91, green: 0.95, blue: 1, alpha: 1).setFill(); screen(560, 262).fill()
    tiles(560, 262, filled: 6, color: ink)

    // Стрелка в круге между телефонами
    let badge = NSBezierPath(ovalIn: NSRect(x: 412, y: 412, width: 200, height: 200))
    NSGraphicsContext.saveGraphicsState(); shadow.set(); NSColor(srgbRed: 1, green: 0.68, blue: 0.14, alpha: 1).setFill(); badge.fill(); NSGraphicsContext.restoreGraphicsState()
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 462, y: 512)); arrow.line(to: NSPoint(x: 560, y: 512))
    arrow.move(to: NSPoint(x: 520, y: 558)); arrow.line(to: NSPoint(x: 566, y: 512)); arrow.line(to: NSPoint(x: 520, y: 466))
    arrow.lineWidth = 27; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    NSColor.white.setStroke(); arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: "Resources/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
var images: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)@\(scale)x.png"
        try draw(size * scale).write(to: folder.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x", "filename": name])
    }
}
let info: [String: Any] = ["author": "xcode", "version": 1]
try JSONSerialization.data(withJSONObject: ["images": images, "info": info], options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent("Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": info], options: .prettyPrinted).write(to: folder.deletingLastPathComponent().appendingPathComponent("Contents.json"))
