import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement
import SnapCore

final class AppState: ObservableObject {
    @Published private(set) var dockApps: [DockApp] = []
    @Published private(set) var dockUpdatedAt: Date?
    /// 注册失败的快捷键：key 为 "slot-N" / "panel" / "manual-<uuid>"
    @Published private(set) var failed: [String: OSStatus] = [:]
    @Published private(set) var lastLatency: (app: String, action: String, ms: Double)?
    @Published private(set) var loginItemStatus: SMAppService.Status = SMAppService.mainApp.status
    @Published private(set) var systemShortcuts: [SystemShortcut] = []

    @Published var modifier: TriggerModifier {
        didSet { UserDefaults.standard.set(modifier.rawValue, forKey: Keys.modifier); rebindHotKeys() }
    }
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: Keys.enabled); rebindHotKeys() }
    }
    @Published var panelShortcut: Shortcut? {
        didSet { save(panelShortcut, Keys.panelShortcut); rebindHotKeys() }
    }
    @Published var captureRegionShortcut: Shortcut? {
        didSet { save(captureRegionShortcut, Keys.captureRegion); rebindHotKeys() }
    }
    @Published var captureFullShortcut: Shortcut? {
        didSet { save(captureFullShortcut, Keys.captureFull); rebindHotKeys() }
    }
    @Published var autoPaste: Bool {
        didSet {
            UserDefaults.standard.set(autoPaste, forKey: Keys.autoPaste)
            NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            EventLog.write("terminated reason=app_quit")
        }
        if autoPaste && !accessibilityTrusted { requestAccessibility() }
        }
    }
    /// 「辅助功能」授权状态，随 Dock 轮询一起刷新，授权后无需重启即可生效
    @Published private(set) var accessibilityTrusted = AXIsProcessTrusted()
    @Published var manualBindings: [ManualBinding] {
        didSet { save(manualBindings, Keys.manualBindings); rebindHotKeys() }
    }
    /// 录制快捷键期间暂停全部全局键，避免按下的组合被自己截走
    @Published var isRecording = false {
        didSet { rebindHotKeys() }
    }

    let switcher = AppSwitcher()
    let panel = PanelController()
    let capturer = ScreenCapturer()
    private var pollTimer: Timer?

    private enum Keys {
        static let modifier = "triggerModifier"
        static let enabled = "dockKeysEnabled"
        static let debugTrigger = "debugTrigger"
        static let panelShortcut = "panelShortcut"
        static let manualBindings = "manualBindings"
        static let captureRegion = "captureRegionShortcut"
        static let captureFull = "captureFullShortcut"
        static let autoPaste = "captureAutoPaste"
    }

    static let pollInterval: TimeInterval = 0.5
    /// 面板默认不占快捷键（⌥` 留给访达），需要时在设置里录制
    static let defaultPanelShortcut: Shortcut? = nil
    static let defaultCaptureRegion = Shortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(optionKey))
    static let defaultCaptureFull = Shortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(optionKey | shiftKey))

    init() {
        let defaults = UserDefaults.standard
        modifier = TriggerModifier(rawValue: defaults.string(forKey: Keys.modifier) ?? "") ?? .option
        enabled = defaults.object(forKey: Keys.enabled) as? Bool ?? true
        panelShortcut = Self.loadShortcut(Keys.panelShortcut, default: Self.defaultPanelShortcut)
        captureRegionShortcut = Self.loadShortcut(Keys.captureRegion, default: Self.defaultCaptureRegion)
        captureFullShortcut = Self.loadShortcut(Keys.captureFull, default: Self.defaultCaptureFull)
        autoPaste = defaults.bool(forKey: Keys.autoPaste)
        manualBindings = Self.load([ManualBinding].self, Keys.manualBindings) ?? []

        panel.state = self
        capturer.autoPaste = { [weak self] in self?.autoPaste ?? false }
        switcher.onLatency = { [weak self] app, action, ms in self?.lastLatency = (app, action, ms) }

        refreshDock()
        refreshSystemShortcuts()
        rebindHotKeys()

        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.refreshDock()
            self?.refreshAccessibility()
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer

        // 调试入口：仅当 defaults 里显式打开 debugTrigger 时生效。object 为槽位号、"panel" 或 "key:<字符>"
        if defaults.bool(forKey: Keys.debugTrigger) {
            DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name("app.snapperfect.debug.trigger"), object: nil, queue: .main
            ) { [weak self] note in
                guard let self, let arg = note.object as? String else { return }
                if arg == "finder" {
                    self.triggerFinder(source: "debug")
                } else if arg == "capture:region" {
                    self.capturer.capture(.region, source: "debug")
                } else if arg == "capture:full" {
                    self.capturer.capture(.fullScreen, source: "debug")
                } else if arg == "panel" {
                    self.panel.toggle(source: "debug")
                } else if arg.hasPrefix("key:") {
                    let ok = self.panel.select(key: String(arg.dropFirst(4)), via: "debug")
                    EventLog.write("debug_panel_key arg=\(arg) matched=\(ok)")
                } else if let slot = Int(arg) {
                    self.trigger(slot: slot, source: "debug")
                }
            }
        }

        if autoPaste && !accessibilityTrusted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.requestAccessibility() }
        }
        EventLog.write("screen_capture_access=\(CGPreflightScreenCaptureAccess()) accessibility=\(AXIsProcessTrusted())")
        EventLog.write("started modifier=\(modifier.rawValue) dock_apps=\(dockApps.count) manual=\(manualBindings.count) panel=\(panelShortcut?.display ?? "none")")
    }

    // MARK: 持久化

    private func save<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.set(Data(), forKey: key) // 显式置空，区别于「从未设置」
        }
    }

    /// 从未设置过 → 用默认值；设置过但被清空（存了空 Data）→ nil
    private static func loadShortcut(_ key: String, default value: Shortcut?) -> Shortcut? {
        guard UserDefaults.standard.object(forKey: key) != nil else { return value }
        return load(Shortcut.self, key)
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key), !data.isEmpty else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // MARK: Dock

    /// 弹出系统的辅助功能授权提示（会把 SnapPerfect 加进列表，用户勾选即可）
    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        EventLog.write("accessibility_prompt")
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func refreshAccessibility() {
        let now = AXIsProcessTrusted()
        guard now != accessibilityTrusted else { return }
        accessibilityTrusted = now
        EventLog.write("accessibility_changed trusted=\(now)")
    }

    func refreshDock() {
        let latest = DockParser.readSystemDock()
        guard latest != dockApps else { return }
        let hadPrevious = !dockApps.isEmpty
        dockApps = latest
        dockUpdatedAt = Date()
        if hadPrevious {
            EventLog.write("dock_changed apps=\(latest.map(\.name).joined(separator: ","))")
        }
    }

    func refreshSystemShortcuts() {
        systemShortcuts = SystemShortcuts.readSystem()
    }

    // MARK: 快捷键注册

    func slotShortcut(_ slot: Int) -> Shortcut {
        Shortcut(keyCode: SlotKeys.keyCodes[slot], modifiers: modifier.carbonFlags)
    }

    func rebindHotKeys() {
        HotKeyCenter.shared.unregisterAll()
        guard !isRecording else {
            EventLog.write("hotkeys_suspended reason=recording")
            return
        }
        var failures: [String: OSStatus] = [:]
        func reg(_ id: String, _ s: Shortcut, _ action: @escaping () -> Void) {
            let status = HotKeyCenter.shared.register(keyCode: s.keyCode, modifiers: s.modifiers, handler: action)
            if status != noErr { failures[id] = status }
        }
        if enabled {
            for slot in 0..<SlotKeys.count {
                reg("slot-\(slot)", slotShortcut(slot)) { [weak self] in self?.trigger(slot: slot, source: "hotkey") }
            }
            reg("finder", finderShortcut) { [weak self] in self?.triggerFinder(source: "hotkey") }
        }
        if let s = captureRegionShortcut {
            reg("capture-region", s) { [weak self] in
                self?.panel.hide(reason: "capture")
                self?.capturer.capture(.region, source: "hotkey")
            }
        }
        if let s = captureFullShortcut {
            reg("capture-full", s) { [weak self] in
                self?.panel.hide(reason: "capture")
                self?.capturer.capture(.fullScreen, source: "hotkey")
            }
        }
        if let s = panelShortcut {
            reg("panel", s) { [weak self] in self?.panel.toggle(source: "hotkey") }
        }
        for b in manualBindings {
            guard let s = b.shortcut else { continue }
            let app = b.app
            reg("manual-\(b.id)", s) { [weak self] in
                self?.panel.hide(reason: "manual")
                self?.switcher.toggle(app, source: "manual")
            }
        }
        failed = failures
        EventLog.write("hotkeys_bound modifier=\(modifier.rawValue) finder=\(enabled ? finderShortcut.display : "off") capture=\(captureRegionShortcut?.display ?? "none")/\(captureFullShortcut?.display ?? "none") panel=\(panelShortcut?.display ?? "none") manual=\(manualBindings.filter { $0.shortcut != nil }.count) failed=\(failures.keys.sorted())")
    }

    func trigger(slot: Int, source: String) {
        guard slot >= 0, slot < dockApps.count else {
            EventLog.write("trigger_empty slot=\(slot) source=\(source)")
            NSSound.beep()
            return
        }
        panel.hide(reason: "slot")
        switcher.toggle(dockApps[slot], source: source)
    }

    var finderShortcut: Shortcut { Shortcut(keyCode: SlotKeys.finderKeyCode, modifiers: modifier.carbonFlags) }

    func triggerFinder(source: String) {
        panel.hide(reason: "finder")
        switcher.toggle(SlotKeys.finder, source: source)
    }

    func shortcutLabel(for slot: Int) -> String? {
        guard slot < SlotKeys.count else { return nil }
        return slotShortcut(slot).display
    }

    // MARK: 冲突

    /// 返回与给定快捷键冲突的说明。owner 用于排除自身（"panel" / "manual-<uuid>" / "slot-N"）。
    func conflicts(for s: Shortcut, owner: String) -> [String] {
        var out: [String] = []
        for sys in systemShortcuts where sys.shortcut == s {
            out.append("系统：\(sys.name)")
        }
        if enabled {
            for slot in 0..<SlotKeys.count where owner != "slot-\(slot)" && slotShortcut(slot) == s {
                let name = slot < dockApps.count ? dockApps[slot].name : "空位"
                out.append("Dock 第 \(slot + 1) 位（\(name)）")
            }
        }
        if enabled, owner != "finder", finderShortcut == s {
            out.append("访达（Dock 最左）")
        }
        if owner != "capture-region", captureRegionShortcut == s {
            out.append("区域截图")
        }
        if owner != "capture-full", captureFullShortcut == s {
            out.append("全屏截图")
        }
        if owner != "panel", panelShortcut == s {
            out.append("呼出面板")
        }
        for b in manualBindings where owner != "manual-\(b.id)" && b.shortcut == s {
            out.append("手动绑定：\(b.name)")
        }
        return out
    }

    /// Dock 数字键与系统快捷键的冲突，按槽位列出
    var slotSystemConflicts: [Int: String] {
        guard enabled else { return [:] }
        var out: [Int: String] = [:]
        for slot in 0..<SlotKeys.count {
            if let sys = systemShortcuts.first(where: { $0.shortcut == slotShortcut(slot) }) {
                out[slot] = sys.name
            }
        }
        return out
    }

    // MARK: 手动绑定

    func addManualBinding(appURL: URL) {
        let bundle = Bundle(url: appURL)
        let name = FileManager.default.displayName(atPath: appURL.path).replacingOccurrences(of: ".app", with: "")
        guard !manualBindings.contains(where: { $0.path == appURL.path }) else { return }
        manualBindings.append(ManualBinding(name: name, bundleID: bundle?.bundleIdentifier, path: appURL.path))
    }

    func setShortcut(_ s: Shortcut?, for id: UUID) {
        guard let i = manualBindings.firstIndex(where: { $0.id == id }) else { return }
        manualBindings[i].shortcut = s
    }

    func removeManualBinding(_ id: UUID) {
        manualBindings.removeAll { $0.id == id }
    }

    // MARK: 开机自启

    var launchAtLogin: Bool { loginItemStatus == .enabled }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            EventLog.write("login_item_error \(error.localizedDescription)")
        }
        loginItemStatus = SMAppService.mainApp.status
    }

    func refreshLoginItemStatus() { loginItemStatus = SMAppService.mainApp.status }
}
