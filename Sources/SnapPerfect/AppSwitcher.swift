import AppKit
import SnapCore

/// 一个键三种行为：没开就启动，开了不在前台就切到前台，已在前台就隐藏。
/// 切前台走 NSWorkspace.openApplication，和点 Dock 图标等价（会发 reopen，最小化或无窗口时也能拉出窗口），
/// 也避开了 macOS 14 起后台应用直接 activate() 常被系统拒绝的问题。
final class AppSwitcher {
    struct Pending {
        let key: String
        let action: String
        let start: UInt64
    }

    private var pending: Pending?
    var onLatency: ((_ app: String, _ action: String, _ ms: Double) -> Void)?

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let pending = self.pending,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  Self.key(for: app) == pending.key || app.bundleIdentifier == pending.key
            else { return }
            let ms = Double(DispatchTime.now().uptimeNanoseconds - pending.start) / 1_000_000
            self.pending = nil
            EventLog.write("activated app=\(pending.key) action=\(pending.action) latency_ms=\(String(format: "%.1f", ms))")
            self.onLatency?(pending.key, pending.action, ms)
        }
    }

    private static func key(for app: NSRunningApplication) -> String {
        app.bundleIdentifier ?? app.bundleURL?.standardizedFileURL.path ?? ""
    }

    private static func key(for app: DockApp) -> String {
        app.bundleID ?? app.url.standardizedFileURL.path
    }

    func runningInstance(of app: DockApp) -> NSRunningApplication? {
        if let id = app.bundleID,
           let r = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { !$0.isTerminated }) {
            return r
        }
        let path = app.url.standardizedFileURL.path
        return NSWorkspace.shared.runningApplications.first {
            $0.bundleURL?.standardizedFileURL.path == path
        }
    }

    func toggle(_ app: DockApp, source: String) {
        let start = DispatchTime.now().uptimeNanoseconds
        let running = runningInstance(of: app)

        if let running, running.isActive {
            running.hide()
            pending = nil
            EventLog.write("hide app=\(Self.key(for: app)) source=\(source)")
            return
        }

        let action = running == nil ? "launch" : "activate"
        pending = Pending(key: Self.key(for: app), action: action, start: start)
        EventLog.write("trigger app=\(Self.key(for: app)) action=\(action) source=\(source)")

        if let running, running.isHidden { running.unhide() }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: config) { _, error in
            if let error {
                EventLog.write("open_failed app=\(Self.key(for: app)) error=\(error.localizedDescription)")
            }
        }
    }
}
