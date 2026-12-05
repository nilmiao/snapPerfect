import Foundation

public struct DockApp: Equatable, Identifiable, Sendable {
    public var id: String { bundleID ?? url.path }
    public let name: String
    public let bundleID: String?
    public let url: URL

    public init(name: String, bundleID: String?, url: URL) {
        self.name = name
        self.bundleID = bundleID
        self.url = url
    }
}

public enum DockParser {
    public static let dockDomain = "com.apple.dock" as CFString

    /// 把 com.apple.dock 的 persistent-apps 数组解析成应用列表。
    /// 跳过分隔符（spacer-tile）、非 .app 条目和字段残缺的条目，保持 Dock 中的顺序。
    public static func parse(persistentApps: [Any]) -> [DockApp] {
        persistentApps.compactMap { item -> DockApp? in
            guard let tile = item as? [String: Any] else { return nil }
            let tileType = tile["tile-type"] as? String ?? "file-tile"
            guard tileType == "file-tile",
                  let data = tile["tile-data"] as? [String: Any],
                  let fileData = data["file-data"] as? [String: Any],
                  let urlString = fileData["_CFURLString"] as? String,
                  !urlString.isEmpty
            else { return nil }

            // _CFURLStringType 15 是 file:// URL，0 是 POSIX 路径
            let url: URL
            if let u = URL(string: urlString), u.isFileURL {
                url = u
            } else {
                url = URL(fileURLWithPath: urlString)
            }
            guard url.pathExtension == "app" else { return nil }

            let label = (data["file-label"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let name = label ?? url.deletingPathExtension().lastPathComponent
            return DockApp(name: name, bundleID: data["bundle-identifier"] as? String, url: url)
        }
    }

    /// 通过 cfprefsd 读取当前用户 Dock 的固定应用（拿到的是 Dock 最新写入值，不依赖磁盘落盘时机）。
    public static func readSystemDock() -> [DockApp] {
        CFPreferencesAppSynchronize(dockDomain)
        guard let raw = CFPreferencesCopyAppValue("persistent-apps" as CFString, dockDomain) as? [Any] else {
            return []
        }
        return parse(persistentApps: raw)
    }
}
