import Foundation

/// 呼出面板里第 11 个以后应用的字母键分配。
/// 优先用名字里的字母（中文名先转拼音），按出现顺序取第一个还没被占用的，再不行就按字母表兜底。
/// 只依赖输入顺序，Dock 不变时分配结果稳定。
public enum PanelKeys {
    public static let alphabet = Array("abcdefghijklmnopqrstuvwxyz")

    public static func latinLetters(_ name: String) -> [Character] {
        let latin = name.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? name
        var seen = Set<Character>()
        return latin.lowercased().filter { ch in
            guard alphabet.contains(ch), !seen.contains(ch) else { return false }
            seen.insert(ch)
            return true
        }.map { $0 }
    }

    public static func assignLetters(names: [String], reserved: Set<Character> = []) -> [Character?] {
        var used = reserved
        return names.map { name in
            let pick = (latinLetters(name) + alphabet).first { !used.contains($0) }
            if let pick { used.insert(pick) }
            return pick
        }
    }
}
