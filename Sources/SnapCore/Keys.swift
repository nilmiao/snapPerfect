import Carbon.HIToolbox
import Foundation

/// 数字键位：第 1 到第 10 个 Dock 应用分别对应 1...9、0。
public enum SlotKeys {
    public static let keyCodes: [UInt32] = [
        UInt32(kVK_ANSI_1), UInt32(kVK_ANSI_2), UInt32(kVK_ANSI_3), UInt32(kVK_ANSI_4), UInt32(kVK_ANSI_5),
        UInt32(kVK_ANSI_6), UInt32(kVK_ANSI_7), UInt32(kVK_ANSI_8), UInt32(kVK_ANSI_9), UInt32(kVK_ANSI_0),
    ]
    public static let labels = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    public static var count: Int { keyCodes.count }

    /// 数字 1 左边的 ` 键，对应 Dock 最左侧的访达（Finder 不在 persistent-apps 里，单独处理）
    public static let finderKeyCode = UInt32(kVK_ANSI_Grave)
    public static let finderLabel = "`"
    public static let finder = DockApp(name: "访达", bundleID: "com.apple.finder",
                                       url: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
}

/// 触发 Dock 数字键用的修饰键组合。
public enum TriggerModifier: String, CaseIterable, Identifiable, Sendable {
    case option, command, control, controlOption, optionCommand

    public var id: String { rawValue }

    public var carbonFlags: UInt32 {
        switch self {
        case .option: return UInt32(optionKey)
        case .command: return UInt32(cmdKey)
        case .control: return UInt32(controlKey)
        case .controlOption: return UInt32(controlKey | optionKey)
        case .optionCommand: return UInt32(optionKey | cmdKey)
        }
    }

    public var symbol: String {
        switch self {
        case .option: return "⌥"
        case .command: return "⌘"
        case .control: return "⌃"
        case .controlOption: return "⌃⌥"
        case .optionCommand: return "⌥⌘"
        }
    }

    public var title: String {
        switch self {
        case .option: return "Option ⌥（推荐）"
        case .command: return "Command ⌘（与浏览器/终端切标签冲突）"
        case .control: return "Control ⌃（与桌面空间切换冲突）"
        case .controlOption: return "Control+Option ⌃⌥"
        case .optionCommand: return "Option+Command ⌥⌘"
        }
    }
}
