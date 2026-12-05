import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement
import SnapCore
import SwiftUI
import UniformTypeIdentifiers

struct AppIcon: View {
    let url: URL
    var size: CGFloat = 20

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .frame(width: size, height: size)
    }
}

// MARK: 快捷键录制

/// 点击后进入录制：按下组合键即保存，Esc 取消，⌫ 清除。录制期间暂停全部全局键。
struct ShortcutRecorder: View {
    @ObservedObject var state: AppState
    let shortcut: Shortcut?
    /// 本快捷键的归属，用于查重时排除自己："panel" / "capture-region" / "capture-full" / "manual-<uuid>"
    let owner: String
    let onChange: (Shortcut?) -> Void

    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? "按下快捷键…" : (shortcut?.display ?? "点击录制"))
                    .font(.system(.body, design: .rounded))
                    .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)
            .tint(recording ? .accentColor : nil)
            if shortcut != nil, !recording {
                Button { onChange(nil) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("清除快捷键")
            }
            if let hint {
                Text(hint).font(.caption).foregroundStyle(.orange)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        hint = nil
        recording = true
        state.isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch Int(event.keyCode) {
            case kVK_Escape:
                stop()
            case kVK_Delete where event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty:
                onChange(nil)
                stop()
            default:
                let s = Shortcut(keyCode: UInt32(event.keyCode),
                                 modifiers: Shortcut.carbon(fromCocoa: event.modifierFlags.rawValue))
                // 和 SnapPerfect 自己的快捷键重复：直接拒绝，保持录制状态；和系统快捷键重复只做提示
                let ownClash = state.conflicts(for: s, owner: owner).filter { !$0.hasPrefix("系统：") }
                if !s.isValidGlobal {
                    hint = "至少带 ⌘ ⌥ ⌃ 之一（F 键除外）"
                } else if let clash = ownClash.first {
                    hint = "\(s.display) 已被「\(clash)」使用，换一个"
                    NSSound.beep()
                } else {
                    onChange(s)
                    stop()
                }
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            state.isRecording = false
        }
    }
}

struct ConflictText: View {
    let items: [String]
    let failedStatus: OSStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let failedStatus {
                Text("注册失败，已被其他应用占用（\(failedStatus)）").foregroundStyle(.red)
            }
            ForEach(items, id: \.self) { Text("冲突：\($0)").foregroundStyle(.orange) }
        }
        .font(.caption)
    }
}

// MARK: 菜单栏

/// 菜单图标：缩到 16pt，并按路径缓存
enum MenuIcons {
    private static var cache: [String: NSImage] = [:]
    static func icon(_ url: URL) -> NSImage {
        if let hit = cache[url.path] { return hit }
        let image = (NSWorkspace.shared.icon(forFile: url.path).copy() as? NSImage) ?? NSImage()
        image.size = NSSize(width: 16, height: 16)
        cache[url.path] = image
        return image
    }
}

extension Shortcut {
    /// 转成 SwiftUI 菜单可显示的快捷键（右对齐显示在菜单项尾部）；无法表示的键返回 nil
    var swiftUI: KeyboardShortcut? {
        let name = KeyNames.name(for: keyCode)
        let key: KeyEquivalent
        switch name {
        case "Space": key = .space
        case "↩": key = .return
        case "⇥": key = .tab
        case "←": key = .leftArrow
        case "→": key = .rightArrow
        case "↑": key = .upArrow
        case "↓": key = .downArrow
        default:
            guard name.count == 1, let ch = name.lowercased().first else { return nil }
            key = KeyEquivalent(ch)
        }
        var mods: SwiftUI.EventModifiers = []
        if modifiers & UInt32(cmdKey) != 0 { mods.insert(.command) }
        if modifiers & UInt32(optionKey) != 0 { mods.insert(.option) }
        if modifiers & UInt32(controlKey) != 0 { mods.insert(.control) }
        if modifiers & UInt32(shiftKey) != 0 { mods.insert(.shift) }
        return KeyboardShortcut(key, modifiers: mods)
    }
}

private struct MenuAppItem: View {
    let app: DockApp
    let shortcut: Shortcut?
    var trailing: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(trailing.map { "\(app.name)    \($0)" } ?? app.name)
            } icon: {
                Image(nsImage: MenuIcons.icon(app.url))
            }
        }
        .keyboardShortcut(shortcut?.swiftUI)
    }
}

struct MenuContent: View {
    @ObservedObject var state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Section("截图到剪贴板") {
            Button("区域截图（拖选大小，空格切窗口）") { state.capturer.capture(.region, source: "menu") }
                .keyboardShortcut(state.captureRegionShortcut?.swiftUI)
            Button("全屏截图（鼠标所在屏幕）") { state.capturer.capture(.fullScreen, source: "menu") }
                .keyboardShortcut(state.captureFullShortcut?.swiftUI)
        }

        Section("Dock") {
            MenuAppItem(app: SlotKeys.finder, shortcut: state.enabled ? state.finderShortcut : nil) {
                state.triggerFinder(source: "menu")
            }
            ForEach(Array(state.dockApps.prefix(SlotKeys.count).enumerated()), id: \.element.id) { slot, app in
                MenuAppItem(app: app, shortcut: state.enabled ? state.slotShortcut(slot) : nil) {
                    state.trigger(slot: slot, source: "menu")
                }
            }
            if state.dockApps.count > SlotKeys.count {
                let rest = Array(state.dockApps.dropFirst(SlotKeys.count))
                let letters = PanelKeys.assignLetters(names: rest.map(\.name))
                Menu("更多应用（\(rest.count)）") {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { i, app in
                        MenuAppItem(app: app, shortcut: nil,
                                    trailing: letters[i].map { "面板 \(String($0).uppercased())" }) {
                            state.trigger(slot: SlotKeys.count + i, source: "menu")
                        }
                    }
                }
            }
        }

        let bound = state.manualBindings.filter { $0.shortcut != nil }
        if !bound.isEmpty {
            Section("手动绑定") {
                ForEach(bound) { b in
                    MenuAppItem(app: b.app, shortcut: b.shortcut) { state.switcher.toggle(b.app, source: "menu") }
                }
            }
        }

        Divider()
        Button("打开呼出面板") { state.panel.toggle(source: "menu") }
            .keyboardShortcut(state.panelShortcut?.swiftUI)
        Toggle("启用 Dock 快捷键", isOn: $state.enabled)
        Button("设置…") {
            openWindow(id: "settings")
            NSApp.activate()
        }
        .keyboardShortcut(",")
        Divider()
        Button("退出 SnapPerfect") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

// MARK: 设置

struct SettingsView: View {
    @ObservedObject var state: AppState

    var body: some View {
        TabView {
            DockTab(state: state).tabItem { Label("Dock 数字键", systemImage: "dock.rectangle") }
            CaptureTab(state: state).tabItem { Label("截图", systemImage: "camera.viewfinder") }
            PanelTab(state: state).tabItem { Label("呼出面板", systemImage: "square.grid.3x3") }
            ManualTab(state: state).tabItem { Label("手动绑定", systemImage: "keyboard") }
            GeneralTab(state: state).tabItem { Label("通用", systemImage: "gearshape") }
        }
        .frame(width: 560, height: 600)
        .onAppear {
            state.refreshLoginItemStatus()
            state.refreshSystemShortcuts()
        }
    }
}

private struct DockTab: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form {
                Toggle("启用", isOn: $state.enabled)
                Picker("修饰键", selection: $state.modifier) {
                    ForEach(TriggerModifier.allCases) { Text($0.title).tag($0) }
                }
                Text("修饰键 + ` 打开访达（Dock 最左），修饰键 + 1…0 打开 Dock 第 1…10 个应用。按一次：没开就启动，在后台就切到前台；已在前台再按一次就隐藏。Dock 调整顺序后自动跟随。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            .frame(height: 170)

            HStack {
                Text("Dock 应用（共 \(state.dockApps.count) 个）").font(.headline)
                Spacer()
                if let at = state.dockUpdatedAt {
                    Text("同步于 \(at.formatted(date: .omitted, time: .standard))").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)

            let sysConflicts = state.slotSystemConflicts
            List {
                ForEach(Array(state.dockApps.enumerated()), id: \.element.id) { slot, app in
                    HStack(spacing: 10) {
                        Text(state.shortcutLabel(for: slot) ?? "面板")
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 50, alignment: .leading)
                            .foregroundStyle(slot < SlotKeys.count ? .primary : .tertiary)
                        AppIcon(url: app.url)
                        Text(app.name)
                        Spacer()
                        if let status = state.failed["slot-\(slot)"] {
                            Text("被占用（\(status)）").font(.caption).foregroundStyle(.red)
                        } else if let sys = sysConflicts[slot] {
                            Text("与系统「\(sys)」冲突").font(.caption).foregroundStyle(.orange)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { state.trigger(slot: slot, source: "settings") }
                }
            }
        }
        .padding(.bottom)
    }
}

private struct CaptureTab: View {
    @ObservedObject var state: AppState

    var body: some View {
        Form {
            Section("快捷键") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("区域截图")
                        Text("拖多大截多大；按空格切换成截单个窗口；Esc 取消").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorder(state: state, shortcut: state.captureRegionShortcut, owner: "capture-region") { state.captureRegionShortcut = $0 }
                }
                if let s = state.captureRegionShortcut {
                    ConflictText(items: state.conflicts(for: s, owner: "capture-region"), failedStatus: state.failed["capture-region"])
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("全屏截图")
                        Text("截鼠标所在的那块屏幕").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorder(state: state, shortcut: state.captureFullShortcut, owner: "capture-full") { state.captureFullShortcut = $0 }
                }
                if let s = state.captureFullShortcut {
                    ConflictText(items: state.conflicts(for: s, owner: "capture-full"), failedStatus: state.failed["capture-full"])
                }
            }
            Section("截完之后") {
                Text("截图总是先进剪贴板，屏幕下方会显示缩略图和像素尺寸。").font(.callout).foregroundStyle(.secondary)
                Toggle("自动粘贴到截图前所在的应用", isOn: $state.autoPaste)
                if state.autoPaste {
                    if state.accessibilityTrusted {
                        Label("辅助功能已授权，截完会自动粘贴", systemImage: "checkmark.circle.fill")
                            .font(.callout).foregroundStyle(.green)
                    } else {
                        Text("需要在 系统设置 > 隐私与安全性 > 辅助功能 中打开 SnapPerfect，否则只复制不粘贴。")
                            .font(.callout).foregroundStyle(.orange)
                        Button("打开辅助功能设置") { state.openAccessibilitySettings() }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct PanelTab: View {
    @ObservedObject var state: AppState

    var body: some View {
        Form {
            Section("呼出快捷键") {
                HStack {
                    Text("快捷键")
                    Spacer()
                    ShortcutRecorder(state: state, shortcut: state.panelShortcut, owner: "panel") { state.panelShortcut = $0 }
                }
                if let s = state.panelShortcut {
                    ConflictText(items: state.conflicts(for: s, owner: "panel"), failedStatus: state.failed["panel"])
                }
                Text("默认不设快捷键（⌥` 已留给访达），也可以从菜单栏打开。")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("说明") {
                Text("面板按 Dock 顺序列出全部应用和手动绑定的应用。前 10 个沿用数字键，其余自动分配字母（优先取名字首字母，中文名按拼音）。蓝色角标来自 Dock，紫色角标来自手动绑定。")
                    .font(.callout).foregroundStyle(.secondary)
                Button("现在打开面板看看") { state.panel.show(source: "settings") }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ManualTab: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("给任意应用设独立快捷键，不限于 Dock 里的应用。")
                .font(.callout).foregroundStyle(.secondary)
                .padding([.horizontal, .top])
            List {
                ForEach(state.manualBindings) { b in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            AppIcon(url: b.app.url, size: 24)
                            Text(b.name)
                            Spacer()
                            ShortcutRecorder(state: state, shortcut: b.shortcut, owner: "manual-\(b.id)") { state.setShortcut($0, for: b.id) }
                            Button { state.removeManualBinding(b.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .help("删除这条绑定")
                        }
                        if let s = b.shortcut {
                            ConflictText(items: state.conflicts(for: s, owner: "manual-\(b.id)"),
                                         failedStatus: state.failed["manual-\(b.id)"])
                                .padding(.leading, 34)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            HStack {
                Button("添加应用…") { pickApp() }
                Spacer()
                Text("\(state.manualBindings.count) 条").font(.caption).foregroundStyle(.secondary)
            }
            .padding([.horizontal, .bottom])
        }
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            panel.urls.forEach { state.addManualBinding(appURL: $0) }
        }
    }
}

private struct GeneralTab: View {
    @ObservedObject var state: AppState

    var body: some View {
        Form {
            Section("启动") {
                Toggle("登录时自动启动", isOn: Binding(get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
                if state.loginItemStatus == .requiresApproval {
                    Text("需要在 系统设置 > 通用 > 登录项 中允许 SnapPerfect。").font(.callout).foregroundStyle(.orange)
                }
            }
            Section("诊断") {
                if let l = state.lastLatency {
                    Text("上次切换：\(l.app) \(l.action) \(String(format: "%.0f", l.ms)) ms")
                } else {
                    Text("还没有切换记录")
                }
                Text("已识别系统快捷键 \(state.systemShortcuts.count) 个，用于冲突提示。")
                Button("打开日志") { NSWorkspace.shared.activateFileViewerSelecting([EventLog.fileURL]) }
            }
        }
        .formStyle(.grouped)
    }
}

/// AppState 在 main.swift 里、SwiftUI 启动之前创建，避免在视图图更新过程中初始化
let sharedState = AppState()

struct SnapPerfectApp: App {
    @ObservedObject private var state = sharedState

    var body: some Scene {
        MenuBarExtra {
            MenuContent(state: state)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        Window("SnapPerfect 设置", id: "settings") {
            SettingsView(state: state)
        }
        .windowResizability(.contentSize)
    }
}
