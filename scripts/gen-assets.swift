import AppKit
import CoreGraphics

// Generates the app icon (1024) and sample images for self-testing.
let outDir = CommandLine.arguments[1]

func savePNG(_ rep: NSBitmapImageRep, _ name: String) {
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: outDir + "/" + name))
}

func saveJPG(_ rep: NSBitmapImageRep, _ name: String) {
    let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])!
    try! data.write(to: URL(fileURLWithPath: outDir + "/" + name))
}

// ---- icon ----
func makeBitmap(_ w: Int, _ h: Int) -> NSBitmapImageRep {
    NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
}

func drawIcon() {
    let size = 1024
    let rep = makeBitmap(size, size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let path = CGPath(roundedRect: rect.insetBy(dx: 48, dy: 48), cornerWidth: 205, cornerHeight: 205, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    let colors = [NSColor(calibratedRed: 0.22, green: 0.51, blue: 0.97, alpha: 1).cgColor,
                  NSColor(calibratedRed: 0.03, green: 0.16, blue: 0.44, alpha: 1).cgColor] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: CGFloat(size), y: 0), options: [])
    NSColor(calibratedWhite: 1.0, alpha: 0.08).setFill()
    NSBezierPath(rect: NSRect(x: 0, y: 780, width: size, height: 244)).fill()
    // subtle rounded square outline
    NSColor(calibratedWhite: 1.0, alpha: 0.14).setStroke()
    let ring = NSBezierPath(roundedRect: rect.insetBy(dx: 108, dy: 108), xRadius: 150, yRadius: 150)
    ring.lineWidth = 10
    ring.stroke()
    // 手 character
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 430, weight: .semibold),
        .foregroundColor: NSColor.white
    ]
    let str = NSAttributedString(string: "手", attributes: attrs)
    let ts = str.size()
    str.draw(at: NSPoint(x: (CGFloat(size) - ts.width) / 2, y: (CGFloat(size) - ts.height) / 2 - 26))
    NSGraphicsContext.restoreGraphicsState()
    savePNG(rep, "icon-1024.png")
}

drawIcon()

// ---- sample images ----
func sample(_ w: Int, _ h: Int, top: NSColor, bottom: NSColor, kind: Int, name: String) {
    let rep = makeBitmap(w, h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.setFillColor(bottom.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(h)), end: CGPoint(x: 0, y: 0), options: [])

    // sun / moon
    ctx.setFillColor(NSColor(calibratedRed: 1, green: 0.92, blue: 0.72, alpha: 0.95).cgColor)
    let r = CGFloat(min(w, h)) * 0.10
    ctx.fillEllipse(in: CGRect(x: CGFloat(w) * 0.68, y: CGFloat(h) * 0.60, width: r * 2, height: r * 2))

    // mountains
    func mountain(_ baseY: CGFloat, _ peakH: CGFloat, _ x0: CGFloat, _ x1: CGFloat, _ color: NSColor) {
        ctx.setFillColor(color.cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x0, y: baseY))
        ctx.addLine(to: CGPoint(x: (x0 + x1) / 2, y: baseY + peakH))
        ctx.addLine(to: CGPoint(x: x1, y: baseY))
        ctx.closePath()
        ctx.fillPath()
    }
    if kind == 0 {
        mountain(CGFloat(h) * 0.28, CGFloat(h) * 0.32, 0, CGFloat(w) * 0.55, NSColor(calibratedRed: 0.20, green: 0.24, blue: 0.38, alpha: 0.9))
        mountain(CGFloat(h) * 0.24, CGFloat(h) * 0.42, CGFloat(w) * 0.35, CGFloat(w) * 1.0, NSColor(calibratedRed: 0.15, green: 0.19, blue: 0.30, alpha: 0.95))
        ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.42, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h) * 0.22))
    } else if kind == 1 {
        ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.38, blue: 0.46, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h) * 0.34))
        mountain(CGFloat(h) * 0.30, CGFloat(h) * 0.36, 0, CGFloat(w) * 0.65, NSColor(calibratedRed: 0.28, green: 0.42, blue: 0.46, alpha: 0.9))
        mountain(CGFloat(h) * 0.30, CGFloat(h) * 0.24, CGFloat(w) * 0.5, CGFloat(w) * 1.0, NSColor(calibratedRed: 0.22, green: 0.35, blue: 0.40, alpha: 0.95))
    } else {
        ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.45, blue: 0.30, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h) * 0.3))
        mountain(CGFloat(h) * 0.28, CGFloat(h) * 0.30, CGFloat(w) * 0.1, CGFloat(w) * 0.8, NSColor(calibratedRed: 0.13, green: 0.36, blue: 0.25, alpha: 0.95))
    }
    NSGraphicsContext.restoreGraphicsState()
    if name.hasSuffix(".jpg") { saveJPG(rep, name) } else { savePNG(rep, name) }
}

sample(1600, 1000, top: NSColor(calibratedRed: 0.25, green: 0.36, blue: 0.62, alpha: 1),
       bottom: NSColor(calibratedRed: 0.95, green: 0.62, blue: 0.38, alpha: 1), kind: 0, name: "01-sunset.png")
sample(1000, 1400, top: NSColor(calibratedRed: 0.55, green: 0.78, blue: 0.92, alpha: 1),
       bottom: NSColor(calibratedRed: 0.86, green: 0.94, blue: 0.98, alpha: 1), kind: 1, name: "02-lake-portrait.jpg")
sample(1400, 900, top: NSColor(calibratedRed: 0.42, green: 0.55, blue: 0.78, alpha: 1),
       bottom: NSColor(calibratedRed: 0.62, green: 0.80, blue: 0.86, alpha: 1), kind: 2, name: "03-hills.png")
sample(1200, 800, top: NSColor(calibratedRed: 0.20, green: 0.28, blue: 0.50, alpha: 1),
       bottom: NSColor(calibratedRed: 0.36, green: 0.38, blue: 0.60, alpha: 1), kind: 0, name: "04-rot-test.png")
print("done")
