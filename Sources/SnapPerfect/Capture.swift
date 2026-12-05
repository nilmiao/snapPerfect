import AppKit
import ApplicationServices
import Carbon.HIToolbox
import SnapCore
import SwiftUI

enum CaptureMode: String {
    case region, fullScreen
}

/// 截图到剪贴板。调用系统 /usr/sbin/screencapture：
///   区域：-i 交互拖选（拖多大截多大；按空格切换成截单个窗口；Esc 取消）
///   全屏：-R 截鼠标所在的那块屏幕
/// 完成后通过剪贴板 changeCount 判断是否真的截到了（Esc 取消时剪贴板不变）。
final class ScreenCapturer {
    private var process: Process?
    private let hud = CaptureHUD()
    var autoPaste: () -> Bool = { false }

    var isCapturing: Bool { process != nil }

    func capture(_ mode: CaptureMode, source: String) {
        guard process == nil else { return }
        let pasteboard = NSPasteboard.general
        let before = pasteboard.changeCount
        let front = NSWorkspace.shared.frontmostApplication
        let start = DispatchTime.now().uptimeNanoseconds

        var args = ["-c"]
        switch mode {
        case .region:
            args += ["-i"]
        case .fullScreen:
            let mouse = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            if let screen {
                let rect = CaptureGeometry.topLeftRect(cocoaFrame: screen.frame, primaryScreenHeight: primaryHeight)
                args += ["-R", CaptureGeometry.rectArgument(rect)]
            }
        }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = args
        p.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                self?.finish(mode: mode, before: before, front: front, start: start, status: proc.terminationStatus, source: source)
            }
        }
        do {
            try p.run()
            process = p
            EventLog.write("capture_start mode=\(mode.rawValue) source=\(source) args=\(args.joined(separator: " "))")
        } catch {
            EventLog.write("capture_failed mode=\(mode.rawValue) error=\(error.localizedDescription)")
            NSSound.beep()
        }
    }

    private func finish(mode: CaptureMode, before: Int, front: NSRunningApplication?, start: UInt64, status: Int32, source: String) {
        process = nil
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != before, let image = NSImage(pasteboard: pasteboard) else {
            EventLog.write("capture_cancelled mode=\(mode.rawValue) status=\(status) elapsed_ms=\(String(format: "%.0f", ms))")
            return
        }
        let pixels = Self.pixelSize(of: image)
        let willPaste = autoPaste()
        EventLog.write("capture_done mode=\(mode.rawValue) source=\(source) size=\(Int(pixels.width))x\(Int(pixels.height)) elapsed_ms=\(String(format: "%.0f", ms)) auto_paste=\(willPaste)")

        if willPaste {
            if AXIsProcessTrusted() {
                hud.show(image: image, pixels: pixels, note: "已粘贴到 \(front?.localizedName ?? "当前应用")")
                paste(into: front)
                return
            }
            // 没有辅助功能权限：弹系统授权提示一次，本次退化为只复制
            EventLog.write("auto_paste_skipped reason=accessibility_not_trusted")
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            hud.show(image: image, pixels: pixels, note: "自动粘贴需要「辅助功能」权限，本次已复制")
            return
        }
        hud.show(image: image, pixels: pixels, note: "已复制到剪贴板 · ⌘V 粘贴")
    }

    private func paste(into app: NSRunningApplication?) {
        app?.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            let src = CGEventSource(stateID: .combinedSessionState)
            let v = CGKeyCode(kVK_ANSI_V)
            let down = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: true)
            let up = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: false)
            down?.flags = .maskCommand
            up?.flags = .maskCommand
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
            EventLog.write("auto_paste app=\(app?.bundleIdentifier ?? "nil")")
        }
    }

    static func pixelSize(of image: NSImage) -> CGSize {
        if let rep = image.representations.first as? NSBitmapImageRep {
            return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        if let rep = image.representations.first {
            return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        }
        return image.size
    }
}

/// 截图完成后在屏幕下方短暂显示缩略图和尺寸，1.6 秒后淡出，不抢焦点、不拦鼠标。
final class CaptureHUD {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(image: NSImage, pixels: CGSize, note: String) {
        let view = HUDView(image: image, sizeText: "\(Int(pixels.width)) × \(Int(pixels.height))", note: note)
        let hosting = NSHostingView(rootView: view)
        let size = hosting.fittingSize

        let panel = self.panel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            self.panel = p
            return p
        }()
        panel.contentView = hosting

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let vf = screen?.visibleFrame ?? .zero
        panel.setFrame(NSRect(x: vf.midX - size.width / 2, y: vf.minY + 80, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel?.animator().alphaValue = 0 }) {
                panel?.orderOut(nil)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }
}

private struct HUDView: View {
    let image: NSImage
    let sizeText: String
    let note: String

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 96, maxHeight: 64)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.2)))
            VStack(alignment: .leading, spacing: 3) {
                Text(sizeText).font(.system(.headline, design: .rounded)).monospacedDigit()
                Text(note).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .fixedSize()
    }
}
