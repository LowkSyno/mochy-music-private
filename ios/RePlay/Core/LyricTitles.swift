import Foundation

/// Song titles the way lyrics sources write them. Japanese titles often sit whole inside 「」, and Korean, Japanese and
/// Hindi songs carry a second name in brackets, "밤편지 (Through the Night)", that some sources know them by.
enum LyricTitles {
    private static let brackets = #"\s*[(（\[【「『《].*?[)）\]】」』》]"#

    /// "Blinding Lights (Remastered)", "晴天（深情版）" and "Song [Live]" all come down to the bare name;
    /// a title that's all brackets keeps what's inside them
    static func bare(_ text: String) -> String {
        let cut = letters(text.replacingOccurrences(of: brackets, with: "", options: .regularExpression))
        return cut.isEmpty ? letters(text) : cut
    }

    private static func letters(_ text: String) -> String {
        text.folding(options: [.widthInsensitive], locale: nil).lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// 「夜に駆ける」 out of "YOASOBI「夜に駆ける」": only when nothing but the artist is written around it
    static func quoted(_ title: String, artist: String) -> String? {
        for (open, close) in [("「", "」"), ("『", "』")] {
            guard let from = title.range(of: open), let to = title.range(of: close, range: from.upperBound..<title.endIndex) else { continue }
            let inside = title[from.upperBound..<to.lowerBound].trimmingCharacters(in: .whitespaces)
            let around = letters(String(title[..<from.lowerBound]) + String(title[to.upperBound...]))
            let by = letters(artist)
            if !inside.isEmpty, around.isEmpty || !by.isEmpty && (around == by || around.contains(by)) { return inside }
        }
        return nil
    }

    /// the song's other name: what's in its brackets, when that's written in another alphabet than the rest
    static func other(_ title: String) -> String? {
        guard let found = title.range(of: #"[(（\[【].+?[)）\]】]"#, options: .regularExpression) else { return nil }
        let inside = String(title[found].dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        let outside = title.replacingCharacters(in: found, with: "")
        guard !letters(inside).isEmpty, !letters(outside).isEmpty, latin(inside) != latin(outside) else { return nil }
        let note = #"(?i)\b(official|video|audio|mv|m/v|lyrics?|live|remix|remaster(ed)?|ver(sion)?|feat|ft|prod|ost|from|cover|teaser)\b"#
        return inside.range(of: note, options: .regularExpression) == nil ? inside : nil
    }

    private static func latin(_ text: String) -> Bool {
        let all = text.unicodeScalars.filter { $0.properties.isAlphabetic }
        return all.filter { $0.value < 0x250 }.count * 2 > all.count
    }
}
