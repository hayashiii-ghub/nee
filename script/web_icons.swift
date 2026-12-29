import AppKit

// Run with swift script/web_icons.swift. Keep the tab icon transparent and the Home Screen tile opaque.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let folder = root.appendingPathComponent("site/public/nee")
let mark = folder.appendingPathComponent("nee-favicon.svg")
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func render(_ file: String, from source: URL, size: Int, background: [CGFloat]? = nil) throws {
    let alpha: CGImageAlphaInfo = background == nil ? .premultipliedLast : .noneSkipLast
    guard let image = NSImage(contentsOf: source),
          let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: size * 4, space: space, bitmapInfo: alpha.rawValue)
    else { throw CocoaError(.fileReadCorruptFile) }
    let box = NSRect(x: 0, y: 0, width: size, height: size)
    if let background {
        guard let gradient = CGGradient(colorSpace: space, colorComponents: background, locations: nil, count: 2)
        else { throw CocoaError(.fileWriteUnknown) }
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: box.height), end: .zero, options: [])
    }
    context.interpolationQuality = .high
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    image.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let result = context.makeImage(),
          let png = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: folder.appendingPathComponent(file), options: .atomic)
}

try render("favicon-32.png", from: mark, size: 32)
// The app viewBox keeps the mouth at 65% height with the original padding.
let home = root.appendingPathComponent("Assets/nee.icon/Assets/01-nee.svg")
try render("apple-touch-icon.png", from: home, size: 180, background: [1, 1, 1, 1, 0.91, 0.92, 0.94, 1])
try render("apple-touch-icon-dark.png", from: home, size: 180, background: [0.20, 0.20, 0.22, 1, 0.075, 0.08, 0.095, 1])
