import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SnapCore

// 命令行自检入口（不启动界面），供构建脚本和验收使用：
//   SnapPerfect --dump-dock          打印解析出的 Dock 应用与对应键位
//   SnapPerfect --selftest-hotkeys   试注册 10 个快捷键并打印结果，退出码非 0 表示有冲突
let args = CommandLine.arguments

if args.contains("--dump-dock") {
    let apps = DockParser.readSystemDock()
    print("dock_apps=\(apps.count)")
    for (i, app) in apps.enumerated() {
        let key = i < SlotKeys.count ? SlotKeys.labels[i] : "-"
        print("\(key)\t\(app.name)\t\(app.bundleID ?? "nil")\t\(app.url.path)")
    }
    exit(apps.isEmpty ? 1 : 0)
}

if args.contains("--selftest-hotkeys") {
    let modName = args.drop(while: { $0 != "--selftest-hotkeys" }).dropFirst().first ?? "option"
    guard let mod = TriggerModifier(rawValue: modName) else {
        print("unknown modifier \(modName)")
        exit(2)
    }
    var failures = 0
    for (i, code) in SlotKeys.keyCodes.enumerated() {
        let status = HotKeyCenter.shared.register(keyCode: code, modifiers: mod.carbonFlags) {}
        print("\(mod.symbol)\(SlotKeys.labels[i]) status=\(status)")
        if status != noErr { failures += 1 }
    }
    HotKeyCenter.shared.unregisterAll()
    print("failures=\(failures)")
    exit(failures == 0 ? 0 : 1)
}

if args.contains("--system-shortcuts") {
    let list = SystemShortcuts.readSystem()
    print("system_shortcuts=\(list.count)")
    for s in list { print("\(s.id)\t\(s.shortcut.display)\t\(s.name)") }
    exit(0)
}

if args.contains("--panel-keys") {
    let dock = DockParser.readSystemDock()
    let rest = Array(dock.dropFirst(SlotKeys.count))
    let letters = PanelKeys.assignLetters(names: rest.map(\.name))
    for (i, app) in dock.prefix(SlotKeys.count).enumerated() { print("\(SlotKeys.labels[i])\t\(app.name)") }
    for (i, app) in rest.enumerated() { print("\(letters[i].map { String($0).uppercased() } ?? "?")\t\(app.name)") }
    exit(0)
}

if let i = args.firstIndex(of: "--menubar-icon-preview") {
    let path = args.dropFirst(i + 1).first ?? "/tmp/menubar-icon.png"
    MenuBarIcon.writePreview(to: path)
    print("preview=\(path)")
    exit(0)
}

// SnapPerfect --login-item status|on|off   查看或切换登录时自动启动（需从已安装的 .app 内调用）
if let i = args.firstIndex(of: "--login-item") {
    let service = SMAppService.mainApp
    let describe: (SMAppService.Status) -> String = {
        switch $0 {
        case .enabled: return "enabled"
        case .notRegistered: return "notRegistered"
        case .requiresApproval: return "requiresApproval"
        case .notFound: return "notFound"
        @unknown default: return "unknown(\($0.rawValue))"
        }
    }
    let op = args.dropFirst(i + 1).first ?? "status"
    do {
        switch op {
        case "on": try service.register()
        case "off": try service.unregister()
        default: break
        }
    } catch {
        print("error=\(error.localizedDescription)")
        print("status=\(describe(service.status))")
        exit(1)
    }
    print("status=\(describe(service.status))")
    exit(0)
}

_ = sharedState
SnapPerfectApp.main()
