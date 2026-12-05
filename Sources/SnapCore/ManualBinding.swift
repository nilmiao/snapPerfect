import Foundation

/// 手动绑定：给任意应用（不限于 Dock）设一个独立快捷键。
public struct ManualBinding: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var bundleID: String?
    public var path: String
    public var shortcut: Shortcut?

    public init(id: UUID = UUID(), name: String, bundleID: String?, path: String, shortcut: Shortcut? = nil) {
        self.id = id
        self.name = name
        self.bundleID = bundleID
        self.path = path
        self.shortcut = shortcut
    }

    public var app: DockApp { DockApp(name: name, bundleID: bundleID, url: URL(fileURLWithPath: path)) }
}
