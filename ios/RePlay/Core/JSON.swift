import Foundation

/// A tiny read-only view over parsed JSON, so YouTube's deeply nested answers can be walked without
/// a hundred `as? [String: Any]` casts. A missing key just gives an empty `J`, never a crash.
struct J {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw }

    init(data: Data) {
        self.raw = try? JSONSerialization.jsonObject(with: data)
    }

    subscript(_ key: String) -> J {
        J((raw as? [String: Any])?[key])
    }

    subscript(_ index: Int) -> J {
        guard let list = raw as? [Any], index >= 0, index < list.count else { return J(nil) }
        return J(list[index])
    }

    var string: String? { raw as? String }
    var int: Int? {
        if let n = raw as? Int { return n }
        if let s = raw as? String { return Int(s) }
        return nil
    }
    var double: Double? {
        if let n = raw as? Double { return n }
        if let n = raw as? Int { return Double(n) }
        if let s = raw as? String { return Double(s) }
        return nil
    }
    var bool: Bool? { raw as? Bool }
    var array: [J] { (raw as? [Any])?.map { J($0) } ?? [] }
    var exists: Bool { raw != nil && !(raw is NSNull) }
    var keys: [String] { (raw as? [String: Any]).map { Array($0.keys) } ?? [] }

    /// joins YouTube's "runs" text pieces
    var runsText: String {
        if let simple = self["simpleText"].string { return simple }
        return self["runs"].array.compactMap { $0["text"].string }.joined()
    }

    var runs: [J] { self["runs"].array }

    /// every object under this one stored under `key`, at any depth (lists keep their order)
    func findAll(_ key: String) -> [J] {
        var out: [J] = []
        J.collect(key, raw, &out)
        return out
    }

    /// the first object under `key`, at any depth
    func first(_ key: String) -> J {
        J.firstMatch(key, raw).map { J($0) } ?? J(nil)
    }

    private static func collect(_ key: String, _ node: Any?, _ out: inout [J]) {
        if let dict = node as? [String: Any] {
            for (k, v) in dict {
                if k == key { out.append(J(v)) }
                collect(key, v, &out)
            }
        } else if let list = node as? [Any] {
            for v in list { collect(key, v, &out) }
        }
    }

    private static func firstMatch(_ key: String, _ node: Any?) -> Any? {
        if let dict = node as? [String: Any] {
            if let hit = dict[key] { return hit }
            for (_, v) in dict {
                if let hit = firstMatch(key, v) { return hit }
            }
        } else if let list = node as? [Any] {
            for v in list {
                if let hit = firstMatch(key, v) { return hit }
            }
        }
        return nil
    }
}
