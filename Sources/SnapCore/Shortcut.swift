import Carbon.HIToolbox
import Foundation

/// 一个快捷键组合。modifiers 用 Carbon 位（cmdKey/optionKey/controlKey/shiftKey），可直接交给 RegisterEventHotKey。
public struct Shortcut: Codable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers & Shortcut.carbonMask
    }

    public static let carbonMask = UInt32(cmdKey | optionKey | controlKey | shiftKey)

    // NSEvent.ModifierFlags 的设备无关位
    public static let cocoaShift: UInt = 1 << 17
    public static let cocoaControl: UInt = 1 << 18
    public static let cocoaOption: UInt = 1 << 19
    public static let cocoaCommand: UInt = 1 << 20

    public static func carbon(fromCocoa flags: UInt) -> UInt32 {
        var m: UInt32 = 0
        if flags & cocoaShift != 0 { m |= UInt32(shiftKey) }
        if flags & cocoaControl != 0 { m |= UInt32(controlKey) }
        if flags & cocoaOption != 0 { m |= UInt32(optionKey) }
        if flags & cocoaCommand != 0 { m |= UInt32(cmdKey) }
        return m
    }

    public var modifierSymbols: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s
    }

    public var display: String { modifierSymbols + KeyNames.name(for: keyCode) }

    /// 作为全局快捷键是否合格：至少带 ⌘/⌥/⌃ 之一，或者是 F 键。只带 ⇧ 的字母键会吃掉正常输入。
    public var isValidGlobal: Bool {
        modifiers & UInt32(cmdKey | optionKey | controlKey) != 0 || KeyNames.isFunctionKey(keyCode)
    }
}

public enum KeyNames {
    private static let table: [UInt32: String] = {
        var t: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
            kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
            kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
            kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
            kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
            kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_ANSI_Grave: "`", kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=",
            kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\",
            kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
            kVK_ANSI_Slash: "/",
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋", kVK_Delete: "⌫",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        ]
        for (i, code) in functionKeyCodes.enumerated() { t[Int(code)] = "F\(i + 1)" }
        return Dictionary(uniqueKeysWithValues: t.map { (UInt32($0.key), $0.value) })
    }()

    public static let functionKeyCodes: [UInt32] = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19,
    ].map { UInt32($0) }

    public static func isFunctionKey(_ code: UInt32) -> Bool { functionKeyCodes.contains(code) }

    public static func name(for code: UInt32) -> String { table[code] ?? "键\(code)" }
}
