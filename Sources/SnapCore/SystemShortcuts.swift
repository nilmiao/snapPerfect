import Carbon.HIToolbox
import Foundation

public struct SystemShortcut: Equatable, Sendable {
    public let id: Int
    public let name: String
    public let shortcut: Shortcut
}

/// 系统快捷键（com.apple.symbolichotkeys）。
/// 系统只把「改动过」的条目写进 plist，没写的按默认值生效，所以要用内置默认表打底，再用 plist 覆盖。
public enum SystemShortcuts {
    public static let names: [Int: String] = {
        var n: [Int: String] = [
            27: "切换到下一个窗口",
            28: "截屏：整个屏幕存为文件", 29: "截屏：整个屏幕拷贝到剪贴板",
            30: "截屏：所选区域存为文件", 31: "截屏：所选区域拷贝到剪贴板",
            184: "截屏和录制选项",
            32: "调度中心", 33: "应用程序窗口", 36: "显示桌面",
            60: "选择上一个输入法", 61: "选择输入法菜单中的下一个输入法",
            64: "显示「聚焦」搜索", 65: "显示「访达」搜索窗口",
            79: "向左移动一个空间", 80: "向左移动一个空间（拖移）",
            81: "向右移动一个空间", 82: "向右移动一个空间（拖移）",
        ]
        for i in 1...16 { n[117 + i] = "切换到桌面 \(i)" }
        return n
    }()

    /// 未写进 plist 时默认启用的常见系统快捷键（macOS 出厂默认值）。
    public static let defaults: [Int: Shortcut] = [
        27: Shortcut(keyCode: UInt32(kVK_ANSI_Grave), modifiers: UInt32(cmdKey)),
        28: Shortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: UInt32(cmdKey | shiftKey)),
        29: Shortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: UInt32(cmdKey | shiftKey | controlKey)),
        30: Shortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: UInt32(cmdKey | shiftKey)),
        31: Shortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: UInt32(cmdKey | shiftKey | controlKey)),
        184: Shortcut(keyCode: UInt32(kVK_ANSI_5), modifiers: UInt32(cmdKey | shiftKey)),
        32: Shortcut(keyCode: UInt32(kVK_UpArrow), modifiers: UInt32(controlKey)),
        33: Shortcut(keyCode: UInt32(kVK_DownArrow), modifiers: UInt32(controlKey)),
        60: Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey)),
        61: Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey)),
        64: Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey)),
        65: Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey | optionKey)),
        79: Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: UInt32(controlKey)),
        81: Shortcut(keyCode: UInt32(kVK_RightArrow), modifiers: UInt32(controlKey)),
    ]

    /// 合并默认表与 plist：plist 中出现的 id 以 plist 为准（含被关闭的），只返回启用且是「普通键」的条目。
    public static func resolve(plist: [String: Any]) -> [SystemShortcut] {
        var result: [Int: Shortcut] = defaults
        for (key, raw) in plist {
            guard let id = Int(key), let entry = raw as? [String: Any] else { continue }
            let enabled = (entry["enabled"] as? NSNumber)?.boolValue ?? (entry["enabled"] as? Bool) ?? false
            guard enabled else {
                result.removeValue(forKey: id)
                continue
            }
            guard let value = entry["value"] as? [String: Any] else { continue } // 启用但没写值 → 保持默认
            guard (value["type"] as? String) == "standard",
                  let params = value["parameters"] as? [Any], params.count == 3,
                  let code = (params[1] as? NSNumber)?.intValue,
                  let flags = (params[2] as? NSNumber)?.uintValue,
                  code >= 0, code < 0xFFFF
            else {
                result.removeValue(forKey: id) // 纯修饰键或无效键位，不会和普通快捷键冲突
                continue
            }
            result[id] = Shortcut(keyCode: UInt32(code), modifiers: Shortcut.carbon(fromCocoa: flags))
        }
        return result.map { SystemShortcut(id: $0.key, name: names[$0.key] ?? "系统快捷键 #\($0.key)", shortcut: $0.value) }
            .sorted { $0.id < $1.id }
    }

    public static func readSystem() -> [SystemShortcut] {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        let plist = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any] ?? [:]
        return resolve(plist: plist)
    }
}
