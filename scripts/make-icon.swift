// 生成 SnapPerfect 应用图标：Resources/AppIcon.icns，以及预览图 build/icon-preview.png
// 用法：swift scripts/make-icon.swift
// 设计：靛蓝→青色渐变的圆角方形底；中央白色键帽印 ⌥（快捷键）；四角取景框角标（截图）；键帽下三个圆点（Dock）。
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let canvas: CGFloat = 1024

func drawIcon(in ctx: CGContext) {
    let s = canvas
    // macOS 图标网格：主体 824×824，居中，圆角约 185
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // 底部投影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(bodyPath)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // 渐变底
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let space = CGColorSpace(name: CGColorSpace.displayP3)!
    let grad = CGGradient(colorsSpace: space, colors: [
        NSColor(srgbRed: 0.12, green: 0.11, blue: 0.36, alpha: 1).cgColor,   // 深靛
        NSColor(srgbRed: 0.27, green: 0.25, blue: 0.85, alpha: 1).cgColor,   // 靛蓝
        NSColor(srgbRed: 0.10, green: 0.72, blue: 0.86, alpha: 1).cgColor,   // 青
    ] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: body.minX, y: body.minY), end: CGPoint(x: body.maxX, y: body.maxY), options: [])
    // 顶部柔光
    let glow = CGGradient(colorsSpace: space, colors: [
        NSColor.white.withAlphaComponent(0.18).cgColor, NSColor.white.withAlphaComponent(0).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: s * 0.35, y: s * 0.85), startRadius: 0,
                           endCenter: CGPoint(x: s * 0.35, y: s * 0.85), endRadius: 520, options: [])
    ctx.restoreGState()

    // 取景框角标
    let frame = CGRect(x: 232, y: 262, width: 560, height: 560)
    let arm: CGFloat = 112
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.92).cgColor)
    ctx.setLineWidth(34)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let corners: [(CGPoint, CGFloat, CGFloat)] = [
        (CGPoint(x: frame.minX, y: frame.maxY), 1, -1),
        (CGPoint(x: frame.maxX, y: frame.maxY), -1, -1),
        (CGPoint(x: frame.minX, y: frame.minY), 1, 1),
        (CGPoint(x: frame.maxX, y: frame.minY), -1, 1),
    ]
    for (p, dx, dy) in corners {
        ctx.move(to: CGPoint(x: p.x, y: p.y + dy * arm))
        ctx.addLine(to: p)
        ctx.addLine(to: CGPoint(x: p.x + dx * arm, y: p.y))
    }
    ctx.strokePath()

    // 键帽
    let key = CGRect(x: 342, y: 400, width: 340, height: 312)
    let keyPath = CGPath(roundedRect: key, cornerWidth: 64, cornerHeight: 64, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 30, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(keyPath)
    ctx.setFillColor(NSColor(white: 0.86, alpha: 1).cgColor) // 键帽侧面
    ctx.fillPath()
    ctx.restoreGState()
    let top = key.insetBy(dx: 18, dy: 18).offsetBy(dx: 0, dy: 14)
    let topPath = CGPath(roundedRect: top, cornerWidth: 50, cornerHeight: 50, transform: nil)
    ctx.saveGState()
    ctx.addPath(topPath)
    ctx.clip()
    let keyGrad = CGGradient(colorsSpace: space, colors: [NSColor.white.cgColor, NSColor(white: 0.95, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(keyGrad, start: CGPoint(x: 0, y: top.maxY), end: CGPoint(x: 0, y: top.minY), options: [])
    ctx.restoreGState()

    // ⌥ 符号（手绘路径，避免依赖字体）
    let g = top.insetBy(dx: 62, dy: 86)
    ctx.setStrokeColor(NSColor(srgbRed: 0.20, green: 0.19, blue: 0.62, alpha: 1).cgColor)
    ctx.setLineWidth(30)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let y1 = g.maxY, y0 = g.minY
    let x0 = g.minX, x3 = g.maxX
    let xa = x0 + g.width * 0.30, xb = x0 + g.width * 0.62
    ctx.move(to: CGPoint(x: x0, y: y1))
    ctx.addLine(to: CGPoint(x: xa, y: y1))
    ctx.addLine(to: CGPoint(x: xb, y: y0))
    ctx.addLine(to: CGPoint(x: x3, y: y0))
    ctx.move(to: CGPoint(x: xb + 10, y: y1))
    ctx.addLine(to: CGPoint(x: x3, y: y1))
    ctx.strokePath()

    // Dock 三点
    let dotY: CGFloat = 330
    for (i, alpha) in [0.55, 0.95, 0.55].enumerated() {
        let cx = s / 2 + CGFloat(i - 1) * 56
        ctx.setFillColor(NSColor.white.withAlphaComponent(alpha).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - 14, y: dotY - 14, width: 28, height: 28))
    }
}

func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let gctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gctx
    let ctx = gctx.cgContext
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / canvas, y: CGFloat(size) / canvas)
    drawIcon(in: ctx)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try render(size: 1024).write(to: root.appendingPathComponent("build/icon-preview.png"))

let out = root.appendingPathComponent("Resources/AppIcon.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try p.run()
p.waitUntilExit()
guard p.terminationStatus == 0 else { print("FAIL: iconutil 退出码 \(p.terminationStatus)"); exit(1) }
print("icns=\(out.path)")
print("preview=\(root.appendingPathComponent("build/icon-preview.png").path)")
