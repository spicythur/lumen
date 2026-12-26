// Gambar ikon Lumen 1024×1024: squircle gelap + notch yang memancarkan cahaya.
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

// Area ikon standar macOS (824 di kanvas 1024, sudut ~185).
let inset: CGFloat = 100
let body = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

// Bayangan lembut di bawah ikon
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: NSColor.black.withAlphaComponent(0.35).cgColor)
NSColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 1).setFill()
squircle.fill()
ctx.restoreGState()

// Gradasi latar
squircle.addClip()
NSGradient(colors: [NSColor(srgbRed: 0.13, green: 0.15, blue: 0.20, alpha: 1),
                    NSColor(srgbRed: 0.04, green: 0.05, blue: 0.07, alpha: 1)])!
    .draw(in: body, angle: -90)

let accent = NSColor(srgbRed: 0.56, green: 0.76, blue: 1.0, alpha: 1)

// Cahaya yang jatuh dari notch
let glowCenter = CGPoint(x: size / 2, y: body.maxY - 150)
let glow = NSGradient(colors: [accent.withAlphaComponent(0.55), accent.withAlphaComponent(0.12), accent.withAlphaComponent(0)],
                      atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
glow.draw(fromCenter: glowCenter, radius: 0, toCenter: glowCenter, radius: 430, options: [])

// Notch: kapsul hitam nempel di tepi atas, dengan bibir bawah yang bersinar
let notchW: CGFloat = 400, notchH: CGFloat = 132
let notch = CGRect(x: size / 2 - notchW / 2, y: body.maxY - notchH, width: notchW, height: notchH + 80)
let notchPath = NSBezierPath(roundedRect: notch, xRadius: 66, yRadius: 66)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 60, color: accent.withAlphaComponent(0.9).cgColor)
NSColor.black.setFill()
notchPath.fill()
ctx.restoreGState()
NSColor.black.setFill()
notchPath.fill()

// Garis cahaya tipis di bibir notch
let lip = NSBezierPath()
lip.move(to: CGPoint(x: notch.minX + 70, y: notch.minY + 2))
lip.line(to: CGPoint(x: notch.maxX - 70, y: notch.minY + 2))
lip.lineWidth = 6
lip.lineCapStyle = .round
accent.withAlphaComponent(0.95).setStroke()
lip.stroke()

// Titik cahaya kecil di dalam notch (kayak lampu kamera)
let dot = CGRect(x: size / 2 + 110, y: notch.minY + 46, width: 26, height: 26)
accent.setFill()
NSBezierPath(ovalIn: dot).fill()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("✓ \(out)")
