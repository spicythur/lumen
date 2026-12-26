// Gambar ikon Lumen 1024×1024: squircle limau, notch hitam, dan cahaya yang memancar ke bawah.
// Pakai: swift tools/make-icon.swift Assets/icon-1024.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

let lime = NSColor(srgbRed: 0.769, green: 0.941, blue: 0.255, alpha: 1)   // #C4F041
let ink = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.10, alpha: 1)       // #1C1C1A

// Area ikon standar macOS (824 di kanvas 1024, sudut ~185).
let inset: CGFloat = 100
let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.28).cgColor)
lime.setFill()
squircle.fill()
ctx.restoreGState()

squircle.addClip()
// Kilau lembut dari atas
NSGradient(colors: [NSColor.white.withAlphaComponent(0.22), NSColor.white.withAlphaComponent(0)])!
    .draw(in: CGRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)

// Notch yang sedang terbuka: menggantung dari tepi atas, sudut atas melengkung keluar
let w: CGFloat = 420, h: CGFloat = 440, r: CGFloat = 120, flare: CGFloat = 34
let top = body.maxY, x0 = size / 2 - w / 2, x1 = size / 2 + w / 2, y0 = top - h
let shape = NSBezierPath()
shape.move(to: CGPoint(x: x0 - flare, y: top))
shape.curve(to: CGPoint(x: x0, y: top - flare), controlPoint1: CGPoint(x: x0 - flare * 0.2, y: top), controlPoint2: CGPoint(x: x0, y: top - flare * 0.2))
shape.line(to: CGPoint(x: x0, y: y0 + r))
shape.curve(to: CGPoint(x: x0 + r, y: y0), controlPoint1: CGPoint(x: x0, y: y0 + r * 0.45), controlPoint2: CGPoint(x: x0 + r * 0.45, y: y0))
shape.line(to: CGPoint(x: x1 - r, y: y0))
shape.curve(to: CGPoint(x: x1, y: y0 + r), controlPoint1: CGPoint(x: x1 - r * 0.45, y: y0), controlPoint2: CGPoint(x: x1, y: y0 + r * 0.45))
shape.line(to: CGPoint(x: x1, y: top - flare))
shape.curve(to: CGPoint(x: x1 + flare, y: top), controlPoint1: CGPoint(x: x1, y: top - flare * 0.2), controlPoint2: CGPoint(x: x1 + flare * 0.2, y: top))
shape.close()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: NSColor.black.withAlphaComponent(0.25).cgColor)
ink.setFill(); shape.fill()
ctx.restoreGState()

// Bar equalizer limau di tengah notch
let bars: [CGFloat] = [100, 200, 150, 240, 120]
let bw: CGFloat = 40, gap: CGFloat = 26
let total = CGFloat(bars.count) * bw + CGFloat(bars.count - 1) * gap
let cy = y0 + h * 0.46
for (i, bh) in bars.enumerated() {
    let bx = size / 2 - total / 2 + CGFloat(i) * (bw + gap)
    lime.setFill()
    NSBezierPath(roundedRect: CGRect(x: bx, y: cy - bh / 2, width: bw, height: bh), xRadius: bw / 2, yRadius: bw / 2).fill()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("✓ \(out)")
