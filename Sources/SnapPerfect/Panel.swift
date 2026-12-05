import AppKit
import Carbon.HIToolbox
import SnapCore
import SwiftUI

struct PanelEntry: Identifiable {
    let id: String
    let key: String
    let app: DockApp
    let running: Bool
    let inDock: Bool
}

/// 不激活自身应用也能成为 key window 的面板：前台应用保持不变，按键却能送到面板。
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class PanelController {
    private let panel: KeyPanel
    private var hosting: NSHostingView<PanelView>?
    private var monitor: Any?
    private(set) var entries: [PanelEntry] = []
    private var iconCache: [String: NSImage] = [:]
    weak var state: AppState?

    init() {
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
                         styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        panel.level = .modalPanel
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            self?.hide(reason: "resign")
        }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle(source: String) {
        if panel.isVisible { hide(reason: source) } else { show(source: source) }
    }

    private func icon(for app: DockApp) -> NSImage {
        if let cached = iconCache[app.url.path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: app.url.path)
        iconCache[app.url.path] = image
        return image
    }

    func buildEntries() -> [PanelEntry] {
        guard let state else { return [] }
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let runningPaths = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.standardizedFileURL.path })
        func isRunning(_ app: DockApp) -> Bool {
            if let id = app.bundleID, runningIDs.contains(id) { return true }
            return runningPaths.contains(app.url.standardizedFileURL.path)
        }

        let dock = state.dockApps
        let dockIDs = Set(dock.map(\.id))
        let extras = state.manualBindings.map(\.app).filter { !dockIDs.contains($0.id) }
        let lettered = Array(dock.dropFirst(SlotKeys.count)) + extras
        let letters = PanelKeys.assignLetters(names: lettered.map(\.name))

        var result: [PanelEntry] = [
            PanelEntry(id: "finder", key: SlotKeys.finderLabel, app: SlotKeys.finder, running: true, inDock: true),
        ]
        for (i, app) in dock.prefix(SlotKeys.count).enumerated() {
            result.append(PanelEntry(id: "d\(i)", key: SlotKeys.labels[i], app: app, running: isRunning(app), inDock: true))
        }
        for (i, app) in lettered.enumerated() {
            let key = letters[i].map { String($0).uppercased() } ?? ""
            result.append(PanelEntry(id: "l\(i)", key: key, app: app, running: isRunning(app), inDock: i < dock.count - SlotKeys.count))
        }
        return result
    }

    func show(source: String) {
        let start = DispatchTime.now().uptimeNanoseconds
        entries = buildEntries()
        // 托管视图在首次显示时才创建：AppState 初始化期间创建 NSHostingView 会触发 SwiftUI 的重入断言
        let view = PanelView(entries: entries, icon: { [weak self] in self?.icon(for: $0) ?? NSImage() },
                             onSelect: { [weak self] in self?.choose($0, via: "click") })
        let hosting: NSHostingView<PanelView>
        if let existing = self.hosting {
            existing.rootView = view
            hosting = existing
        } else {
            hosting = NSHostingView(rootView: view)
            self.hosting = hosting
            panel.contentView = hosting
        }
        let size = hosting.fittingSize
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2 + visible.height * 0.12)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.makeKeyAndOrderFront(nil)

        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, self.panel.isKeyWindow else { return event }
                self.handleKey(event)
                return nil
            }
        }
        DispatchQueue.main.async {
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            EventLog.write("panel_shown entries=\(self.entries.count) source=\(source) latency_ms=\(String(format: "%.1f", ms))")
        }
    }

    func hide(reason: String) {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        EventLog.write("panel_hidden reason=\(reason)")
    }

    private func handleKey(_ event: NSEvent) {
        if event.keyCode == UInt16(kVK_Escape) {
            hide(reason: "escape")
            return
        }
        guard let ch = event.charactersIgnoringModifiers?.lowercased(), !ch.isEmpty else { return }
        if !select(key: ch, via: "key") { NSSound.beep() }
    }

    @discardableResult
    func select(key: String, via: String) -> Bool {
        guard let entry = entries.first(where: { $0.key.lowercased() == key.lowercased() }) else { return false }
        choose(entry, via: via)
        return true
    }

    private func choose(_ entry: PanelEntry, via: String) {
        hide(reason: "select")
        state?.switcher.toggle(entry.app, source: "panel-\(via)")
    }
}

struct PanelView: View {
    let entries: [PanelEntry]
    let icon: (DockApp) -> NSImage
    let onSelect: (PanelEntry) -> Void

    private let columns = Array(repeating: GridItem(.fixed(86), spacing: 6), count: 8)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(entries) { entry in
                    PanelTile(entry: entry, image: icon(entry.app))
                        .onTapGesture { onSelect(entry) }
                }
            }
            HStack {
                Text("按键切换，已在前台则隐藏 · Esc 关闭")
                Spacer()
                Text("\(entries.filter(\.running).count)/\(entries.count) 运行中")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .fixedSize()
    }
}

private struct PanelTile: View {
    let entry: PanelEntry
    let image: NSImage

    var body: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topLeading) {
                Image(nsImage: image)
                    .resizable()
                    .frame(width: 48, height: 48)
                    .padding(.top, 6)
                    .padding(.leading, 10)
                Text(entry.key)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .frame(minWidth: 20, minHeight: 20)
                    .background(entry.inDock ? Color.accentColor : Color.purple, in: RoundedRectangle(cornerRadius: 5))
                    .foregroundStyle(.white)
            }
            .frame(width: 70, height: 58)
            Text(entry.app.name)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 80)
            Circle()
                .fill(entry.running ? Color.primary.opacity(0.6) : .clear)
                .frame(width: 4, height: 4)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
