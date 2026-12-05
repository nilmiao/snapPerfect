import Carbon.HIToolbox
import Foundation
import Testing
@testable import SnapCore

// MARK: 系统快捷键合并

private func entry(enabled: Bool, ascii: Int = 65535, key: Int? = nil, flags: Int = 0, type: String = "standard") -> [String: Any] {
    var e: [String: Any] = ["enabled": NSNumber(value: enabled)]
    if let key {
        e["value"] = ["parameters": [NSNumber(value: ascii), NSNumber(value: key), NSNumber(value: flags)], "type": type] as [String: Any]
    }
    return e
}

@Test func defaultsApplyWhenAbsentFromPlist() {
    let list = SystemShortcuts.resolve(plist: [:])
    let spotlight = list.first { $0.id == 64 }
    #expect(spotlight?.shortcut == Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(cmdKey)))
}

@Test func plistDisableRemovesDefault() {
    let list = SystemShortcuts.resolve(plist: ["64": entry(enabled: false)])
    #expect(!list.contains { $0.id == 64 })
}

@Test func plistOverrideAndCocoaFlagConversion() {
    // 把 Spotlight 改成 ⌥Space：Cocoa option 位 = 1<<19
    let list = SystemShortcuts.resolve(plist: ["64": entry(enabled: true, ascii: 32, key: kVK_Space, flags: 1 << 19)])
    #expect(list.first { $0.id == 64 }?.shortcut == Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)))
}

@Test func enabledWithoutValueKeepsDefault() {
    let list = SystemShortcuts.resolve(plist: ["60": entry(enabled: true)])
    #expect(list.first { $0.id == 60 }?.shortcut == Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey)))
}

@Test func modifierOnlyAndUnknownIDs() {
    let list = SystemShortcuts.resolve(plist: [
        "164": entry(enabled: true, ascii: 262144, key: 0, flags: 0, type: "modifier"),
        "118": entry(enabled: true, ascii: 65535, key: kVK_ANSI_1, flags: 1 << 18),
        "999": entry(enabled: true, ascii: 65535, key: kVK_ANSI_K, flags: 1 << 20),
    ])
    #expect(!list.contains { $0.id == 164 })
    #expect(list.first { $0.id == 118 }?.name == "切换到桌面 1")
    #expect(list.first { $0.id == 118 }?.shortcut.display == "⌃1")
    #expect(list.first { $0.id == 999 }?.name == "系统快捷键 #999")
}

// MARK: 快捷键显示与合法性

@Test func shortcutDisplayOrderAndValidity() {
    let s = Shortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(cmdKey | shiftKey | optionKey | controlKey))
    #expect(s.display == "⌃⌥⇧⌘K")
    #expect(Shortcut(keyCode: UInt32(kVK_ANSI_Grave), modifiers: UInt32(optionKey)).display == "⌥`")
    #expect(!Shortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: UInt32(shiftKey)).isValidGlobal)
    #expect(!Shortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: 0).isValidGlobal)
    #expect(Shortcut(keyCode: UInt32(kVK_F5), modifiers: 0).isValidGlobal)
    #expect(Shortcut.carbon(fromCocoa: (1 << 20) | (1 << 17)) == UInt32(cmdKey | shiftKey))
}

@Test func shortcutCodableRoundTrip() throws {
    let b = ManualBinding(name: "微信", bundleID: "com.tencent.xinWeChat", path: "/Applications/WeChat.app",
                          shortcut: Shortcut(keyCode: UInt32(kVK_ANSI_W), modifiers: UInt32(optionKey)))
    let data = try JSONEncoder().encode([b])
    let back = try JSONDecoder().decode([ManualBinding].self, from: data)
    #expect(back == [b])
    #expect(back[0].app.url.path == "/Applications/WeChat.app")
}

// MARK: 面板字母分配

@Test func lettersPreferNameAndStayUnique() {
    let letters = PanelKeys.assignLetters(names: ["Devin", "Mole", "Typeless", "OBS", "Clash Verge", "Mos"])
    #expect(letters == ["d", "m", "t", "o", "c", "s"]) // Mos 的 m、o 已被占，取 s
    let all = PanelKeys.assignLetters(names: (0..<26).map { _ in "aaa" })
    #expect(Set(all.compactMap { $0 }).count == 26)
    #expect(PanelKeys.assignLetters(names: (0..<27).map { _ in "x" }).last == .some(nil))
}

@Test func chineseNamesUsePinyin() {
    #expect(PanelKeys.latinLetters("终端").first == "z")
    #expect(PanelKeys.latinLetters("妙言").first == "m")
    #expect(PanelKeys.latinLetters("iPhone镜像").first == "i")
}
