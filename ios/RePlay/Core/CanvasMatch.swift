// How a source's artist is checked against the playing song's, so another artist's loop never plays.
// Ported from BitChord by TeamBitChord (GPL v3): https://github.com/TeamBitChord/BitChord
import Foundation

enum CanvasMatch {
    private static let between = #"(?i)\s*,\s*|\s*&\s*|\s+×\s+|\s+x\s+|\bfeat\.?(?=\s)|\bft\.?(?=\s)|\bfeaturing\b|\bwith\b"#

    /// case, accents, signs and spaces differ between services for the same name
    static func fold(_ text: String) -> String {
        text.lowercased()
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }

    /// "Metro Boomin, The Weeknd & 21 Savage" → each of them, folded; YouTube's "- Topic" and "VEVO" come off first
    static func artists(_ raw: String) -> [String] {
        let bare = raw.replacingOccurrences(of: #"(?i)\s+-\s+topic$|vevo$"#, with: "", options: .regularExpression)
        let cut = bare.replacingOccurrences(of: between, with: "\u{1}", options: .regularExpression)
        return cut.components(separatedBy: "\u{1}").map(fold).filter { !$0.isEmpty }
    }

    /// Whether the song's own artist is one of the names credited. Whole names only: "Drake" isn't "Drake Bell", and "Ye"
    /// isn't in "Kanye". Guests may be missing, services don't agree on those.
    static func credited(_ candidate: String, wanted: String) -> Bool {
        let whole = fold(candidate)
        guard !whole.isEmpty else { return false }
        if whole == fold(wanted) { return true }
        let asked = artists(wanted), there = artists(candidate)
        guard let lead = asked.first else { return false }
        return there.contains(lead) || asked.joined() == there.joined()
    }

    /// a slowed, sped up, reverb, 8D or bass boosted copy's title as the original has it: those can use its canvas
    static func original(_ title: String) -> String {
        let words = #"(?:slowed|sped[ -]?up|speed[ -]?up|nightcore|daycore|reverb(?:ed)?|bass[ -]?boost(?:ed)?|8d)"#
        let bare = title
            .replacingOccurrences(of: #"(?i)\s*[(\[][^)\]]*\b"# + words + #"\b[^)\]]*[)\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)[\s\-–—|~,]+(?:(?:super|ultra|perfectly|tiktok)\s+)?"# + words + #"(?:[\s+&x,/]+(?:and\s+|n\s+)?(?:"# + words + #"|audio|version|remix))*\s*$"#,
                                  with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return bare.isEmpty ? title : bare
    }
}
