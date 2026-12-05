import AppKit

/// 菜单栏图标：取景框四角 + 中央 ⌥，与应用图标同一造型。
/// 矢量绘制、模板图（isTemplate），系统按浅色/深色菜单栏自动着色。
enum MenuBarIcon {
    static let image: NSImage = make(size: 18)

    static func make(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let u = rect.width / 18 // 以 18pt 为设计基准
            NSColor.black.setStroke()

            // 四角取景框
            let inset = 1.6 * u, arm = 4.6 * u
            let f = rect.insetBy(dx: inset, dy: inset)
            let corners = NSBezierPath()
            corners.lineWidth = 1.7 * u
            corners.lineCapStyle = .round
            corners.lineJoinStyle = .round
            let pts: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (f.minX, f.maxY, 1, -1), (f.maxX, f.maxY, -1, -1),
                (f.minX, f.minY, 1, 1), (f.maxX, f.minY, -1, 1),
            ]
            for (x, y, dx, dy) in pts {
                corners.move(to: NSPoint(x: x, y: y + dy * arm))
                corners.line(to: NSPoint(x: x, y: y))
                corners.line(to: NSPoint(x: x + dx * arm, y: y))
            }
            corners.stroke()

            // ⌥
            let g = NSRect(x: 5.2 * u, y: 6.4 * u, width: 7.6 * u, height: 5.2 * u)
            let opt = NSBezierPath()
            opt.lineWidth = 1.5 * u
            opt.lineCapStyle = .round
            opt.lineJoinStyle = .round
            let xa = g.minX + g.width * 0.30, xb = g.minX + g.width * 0.62
            opt.move(to: NSPoint(x: g.minX, y: g.maxY))
            opt.line(to: NSPoint(x: xa, y: g.maxY))
            opt.line(to: NSPoint(x: xb, y: g.minY))
            opt.line(to: NSPoint(x: g.maxX, y: g.minY))
            opt.move(to: NSPoint(x: xb + 0.4 * u, y: g.maxY))
            opt.line(to: NSPoint(x: g.maxX, y: g.maxY))
            opt.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "SnapPerfect"
        return image
    }

    /// 预览：在浅色与深色底上各画一份，供人工检查（--menubar-icon-preview <png 路径>）
    static func writePreview(to path: String, scale: CGFloat = 4) {
        let pt: CGFloat = 18
        let px = Int(pt * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px * 2 + 24, pixelsHigh: px + 16, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (i, (bg, fg)) in [(NSColor(white: 0.93, alpha: 1), NSColor.black), (NSColor(white: 0.16, alpha: 1), NSColor.white)].enumerated() {
            let cell = NSRect(x: CGFloat(i * (px + 16) + 4), y: 4, width: CGFloat(px + 8), height: CGFloat(px + 8))
            bg.setFill()
            NSBezierPath(roundedRect: cell, xRadius: 8, yRadius: 8).fill()
            let icon = make(size: CGFloat(px))
            let tinted = NSImage(size: icon.size, flipped: false) { r in
                icon.draw(in: r)
                fg.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: cell.insetBy(dx: 4, dy: 4))
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
