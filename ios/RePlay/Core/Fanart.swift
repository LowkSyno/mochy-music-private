import Foundation
import UIKit

/// Fan-made artist logos from fanart.tv, for artists Apple Music has no clean logo for (Lana Del Rey's
/// only comes on a white box, for one). Same source as the Android app.
///
/// fanart.tv needs a key. The GitHub build can put one in (the FANART_API_KEY secret, never in the
/// code), and anyone can use their own in Settings → Integrations instead. Without a key this does nothing.
/// Only the HD logos (800 × 310) are used, the most liked first, and only ones that are cut out and
/// light enough to read on a dark banner.
actor Fanart {
    static let shared = Fanart()
    /// your own key, from Settings; it wins over the built-in one
    static let ownKeyKey = "rp.fanartKey"

    struct Logo: @unchecked Sendable {
        let image: UIImage
        /// how wide it is for its height, after the empty edges are cut off
        let aspect: Double
    }

    private static let fanart = "https://webservice.fanart.tv/v3/music/"
    private static let musicBrainz = "https://musicbrainz.org/ws/2/artist/"
    // MusicBrainz asks every app to say who it is and to ask at most once a second
    private static let userAgent = "ReplayIOS/1.0 ( https://github.com/realidkroo/mochy-music )"

    private let session: URLSession
    private var found: [String: Logo?] = [:]
    private var lastMusicBrainz = Date.distantPast

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
    }

    /// your key if you set one, else the one the build came with
    static var key: String {
        let own = (UserDefaults.standard.string(forKey: ownKeyKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !own.isEmpty { return own }
        return builtInKey
    }

    static var builtInKey: String {
        (Bundle.main.object(forInfoDictionaryKey: "RPFanartKey") as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// the artist's fancy logo, ready to show, or nil when there's no key, no sure match or nothing usable
    func logo(for name: String) async -> Logo? {
        let key = Self.key
        let plain = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !plain.isEmpty else { return nil }
        let cacheKey = plain.lowercased()
        if let known = found[cacheKey] { return known }
        guard let id = await musicBrainzId(plain) else {
            await note("no sure MusicBrainz match")
            return nil
        }
        guard let links = await hdLogos(id: id, key: key) else { return nil }
        // the most liked one that works on a dark banner
        for link in links.prefix(4) {
            guard let data = await fetch(link), let image = UIImage(data: data),
                  let ready = Self.prepare(image) else { continue }
            found[cacheKey] = ready
            await note("HD logo found (\(links.count) to pick from)")
            return ready
        }
        await note("\(links.count) HD logos, none usable")
        found[cacheKey] = .some(nil)
        return nil
    }

    // MARK: - asking

    /// fanart.tv files artists under their MusicBrainz id; only an exact name match counts,
    /// so a namesake's logo never shows up
    private func musicBrainzId(_ name: String) async -> String? {
        var url = URLComponents(string: Self.musicBrainz)
        url?.queryItems = [
            .init(name: "query", value: "artist:\"\(name.replacingOccurrences(of: "\"", with: ""))\""),
            .init(name: "limit", value: "5"),
            .init(name: "fmt", value: "json"),
        ]
        guard let link = url?.url else { return nil }
        let wait = lastMusicBrainz.addingTimeInterval(1.1).timeIntervalSinceNow
        if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
        lastMusicBrainz = Date()
        var request = URLRequest(url: link)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let artists = json["artists"] as? [[String: Any]] else { return nil }
        let match = artists.first { artist in
            let score = (artist["score"] as? Int) ?? Int(artist["score"] as? String ?? "") ?? 0
            let found = artist["name"] as? String ?? ""
            return score >= 90 && found.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        return match?["id"] as? String
    }

    /// the artist's HD logos, most liked first; nil when fanart.tv couldn't be asked
    private func hdLogos(id: String, key: String) async -> [URL]? {
        var url = URLComponents(string: Self.fanart + id)
        url?.queryItems = [.init(name: "api_key", value: key)]
        guard let link = url?.url,
              let (data, response) = try? await session.data(from: link),
              let status = (response as? HTTPURLResponse)?.statusCode else {
            await note("couldn't reach fanart.tv")
            return nil
        }
        // 404 is fanart.tv saying it has nothing for them
        if status == 404 { return [] }
        if status == 401 || status == 403 {
            await note("fanart.tv turned the key down")
            return nil
        }
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let entries = json["hdmusiclogo"] as? [[String: Any]] ?? []
        func likes(_ entry: [String: Any]) -> Int {
            (entry["likes"] as? Int) ?? Int(entry["likes"] as? String ?? "") ?? 0
        }
        return entries.sorted { likes($0) > likes($1) }.compactMap { entry in
            guard var raw = entry["url"] as? String else { return nil }
            if raw.hasPrefix("http://") { raw = "https://" + raw.dropFirst("http://".count) }
            return raw.hasPrefix("https://") ? URL(string: raw) : nil
        }
    }

    private func fetch(_ url: URL) async -> Data? {
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    private func note(_ text: String) async {
        await AppLog.note("fanart: \(text)")
    }

    // MARK: - tidying the picture

    /// fanart.tv's logos sit in the middle of an 800 × 310 canvas: this cuts off the empty edges so the logo
    /// lines up with the page, and turns down ones that aren't cut out or are too dark to read on the banner
    static func prepare(_ image: UIImage) -> Logo? {
        guard let cg = image.cgImage else { return nil }
        let width = cg.width, height = cg.height
        guard width > 0, height > 0, width * height <= 4_000_000 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drew = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { return nil }

        var minX = width, minY = height, maxX = -1, maxY = -1
        var clear = 0
        var brightness = 0.0
        var weight = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let alpha = pixels[i + 3]
                if alpha < 24 {
                    clear += 1
                    continue
                }
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
                // premultiplied, so the brightest channel over alpha is the colour's own brightness
                let a = Double(alpha)
                let value = Double(max(pixels[i], pixels[i + 1], pixels[i + 2])) / a
                brightness += min(value, 1) * a
                weight += a
            }
        }
        guard maxX >= minX, maxY >= minY, weight > 0 else { return nil }
        // a real logo leaves gaps between the letters, and a dark one would vanish on the banner
        guard clear >= width * height / 10, brightness / weight >= 0.35 else { return nil }

        let box = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard box.width >= 40, box.height >= 12, let cropped = cg.cropping(to: box) else { return nil }
        let trimmed = UIImage(cgImage: cropped, scale: 1, orientation: .up)
        return Logo(image: trimmed, aspect: box.width / box.height)
    }
}
