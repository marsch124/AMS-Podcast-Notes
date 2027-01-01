import AppKit
import CoreGraphics

// App icon: a flat calm deep blue (#2F62C9) and ONE white hand-drawn symbol: a speech bubble with a small bookmark
// ribbon in it. 24-point grid, one 1.9 stroke with round ends, no fill, opaque on iPhone (TestFlight refuses
// transparency). Hand-drawn, because Apple's licence does not allow SF Symbols in app icons.
//   Run from the repo:  swift Tools/make-icon.swift
let blue = CGColor(red: 0x2F / 255.0, green: 0x62 / 255.0, blue: 0xC9 / 255.0, alpha: 1)
func symbol(_ ctx: CGContext) {
    // The bubble: a soft box with its tail at the lower left. Drawn by hand, so no two corners are quite alike.
    let bubble = CGMutablePath()
    bubble.move(to: CGPoint(x: 10.9, y: 16.7))
    bubble.addCurve(to: CGPoint(x: 17.3, y: 16.6), control1: CGPoint(x: 13.0, y: 16.8), control2: CGPoint(x: 15.2, y: 16.75))
    bubble.addCurve(to: CGPoint(x: 20.9, y: 13.1), control1: CGPoint(x: 19.6, y: 16.5), control2: CGPoint(x: 20.85, y: 15.3))
    bubble.addCurve(to: CGPoint(x: 20.8, y: 7.5), control1: CGPoint(x: 20.95, y: 11.2), control2: CGPoint(x: 20.9, y: 9.3))
    bubble.addCurve(to: CGPoint(x: 17.2, y: 3.9), control1: CGPoint(x: 20.7, y: 5.2), control2: CGPoint(x: 19.5, y: 3.95))
    bubble.addCurve(to: CGPoint(x: 6.7, y: 4.0), control1: CGPoint(x: 13.7, y: 3.8), control2: CGPoint(x: 10.2, y: 3.85))
    bubble.addCurve(to: CGPoint(x: 3.1, y: 7.6), control1: CGPoint(x: 4.4, y: 4.1), control2: CGPoint(x: 3.2, y: 5.3))
    bubble.addCurve(to: CGPoint(x: 3.2, y: 13.0), control1: CGPoint(x: 3.05, y: 9.4), control2: CGPoint(x: 3.1, y: 11.2))
    bubble.addCurve(to: CGPoint(x: 6.5, y: 16.6), control1: CGPoint(x: 3.3, y: 15.2), control2: CGPoint(x: 4.4, y: 16.45))
    bubble.addCurve(to: CGPoint(x: 6.2, y: 20.4), control1: CGPoint(x: 6.55, y: 17.9), control2: CGPoint(x: 6.4, y: 19.2))
    bubble.addCurve(to: CGPoint(x: 10.9, y: 16.7), control1: CGPoint(x: 7.9, y: 19.3), control2: CGPoint(x: 9.5, y: 18.0))
    ctx.addPath(bubble)
    // The bookmark ribbon, with its notch.
    let ribbon = CGMutablePath()
    ribbon.move(to: CGPoint(x: 9.5, y: 7.3))
    ribbon.addCurve(to: CGPoint(x: 14.5, y: 7.25), control1: CGPoint(x: 11.2, y: 7.2), control2: CGPoint(x: 12.9, y: 7.2))
    ribbon.addCurve(to: CGPoint(x: 14.55, y: 13.5), control1: CGPoint(x: 14.6, y: 9.3), control2: CGPoint(x: 14.6, y: 11.4))
    ribbon.addCurve(to: CGPoint(x: 12.0, y: 11.5), control1: CGPoint(x: 13.7, y: 12.9), control2: CGPoint(x: 12.85, y: 12.2))
    ribbon.addCurve(to: CGPoint(x: 9.45, y: 13.55), control1: CGPoint(x: 11.15, y: 12.2), control2: CGPoint(x: 10.3, y: 12.9))
    ribbon.addCurve(to: CGPoint(x: 9.5, y: 7.3), control1: CGPoint(x: 9.4, y: 11.5), control2: CGPoint(x: 9.42, y: 9.4))
    ribbon.closeSubpath()
    ctx.addPath(ribbon)
    ctx.setLineWidth(1.9); ctx.strokePath()
}
/// `tile`: the part of the canvas the coloured tile fills (1 = edge to edge, for iPhone; the Mac tile is smaller and rounded).
func draw(size: Int, tile: CGFloat, rounded: Bool, alpha: Bool, ground: CGColor = blue) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: info)!
    let side = CGFloat(size) * tile, inset = (CGFloat(size) - side) / 2
    let rect = CGRect(x: inset, y: inset, width: side, height: side)
    ctx.saveGState()
    if rounded { ctx.addPath(CGPath(roundedRect: rect, cornerWidth: side * 0.2237, cornerHeight: side * 0.2237, transform: nil)); ctx.clip() } else { ctx.clip(to: rect) }
    ctx.setFillColor(ground); ctx.fill(rect)
    ctx.restoreGState()
    let share: CGFloat = 0.78, s = side * share / 24, off = inset + (side - 24 * s) / 2
    ctx.translateBy(x: off, y: CGFloat(size) - off)   // flip so the 24 grid reads top-down like an SVG
    ctx.scaleBy(x: s, y: -s)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    symbol(ctx)
    return ctx.makeImage()!
}
let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
func write(_ img: CGImage, _ name: String) { try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name)) }
write(draw(size: 1024, tile: 1, rounded: false, alpha: false), "icon-1024.png")
for (name, px) in [("mac-16", 16), ("mac-16@2x", 32), ("mac-32", 32), ("mac-32@2x", 64), ("mac-128", 128), ("mac-128@2x", 256), ("mac-256", 256), ("mac-256@2x", 512), ("mac-512", 512), ("mac-512@2x", 1024)] {
    write(draw(size: px, tile: 0.805, rounded: true, alpha: true), name + ".png")
}
// The icons he can choose on the iPhone and iPad (since 0.8): the same drawing on other calm grounds, and a small picture of each for Settings.
let sets = dir.deletingLastPathComponent()
func folder(_ name: String, _ json: String) -> URL {
    let d = sets.appendingPathComponent(name); try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    try! json.write(to: d.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8); return d
}
func save(_ img: CGImage, _ to: URL) { try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: to) }
for (name, hex) in [("Blue", 0x2F62C9), ("Green", 0x2E7D3A), ("Violet", 0x7449C4), ("Copper", 0x9A5419), ("Slate", 0x5B6472), ("Night", 0x1B2338)] {
    let c = CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    save(draw(size: 180, tile: 1, rounded: false, alpha: false, ground: c), folder("icon-\(name).imageset", #"{"images":[{"idiom":"universal","scale":"3x","filename":"i.png"}],"info":{"author":"xcode","version":1}}"#).appendingPathComponent("i.png"))
    if name != "Blue" { save(draw(size: 1024, tile: 1, rounded: false, alpha: false, ground: c), folder("AppIcon-\(name).appiconset", #"{"images":[{"idiom":"universal","platform":"ios","size":"1024x1024","filename":"i.png"}],"info":{"author":"xcode","version":1}}"#).appendingPathComponent("i.png")) }
}
print("wrote icons to", dir.path)
