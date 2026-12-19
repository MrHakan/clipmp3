import Foundation

/// Finds downloadable links in whatever text is on the clipboard.
public enum Links {
    static let schemes: Set<String> = ["http", "https", "ftp"]

    /// Returns http(s)/ftp links in order of appearance, without duplicates.
    /// A bare domain ("youtu.be/abc") is accepted only when it is the whole text.
    public static func extract(from text: String, limit: Int = 100) -> [URL] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf16.count <= 200_000,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return [] }
        let singleToken = !trimmed.contains(where: { $0.isWhitespace })
        let ns = trimmed as NSString
        var seen = Set<String>()
        var out: [URL] = []
        for match in detector.matches(in: trimmed, range: NSRange(location: 0, length: ns.length)) {
            guard let url = match.url, let scheme = url.scheme?.lowercased(), schemes.contains(scheme),
                  let host = url.host, !host.isEmpty else { continue }
            let raw = ns.substring(with: match.range).lowercased()
            let explicit = raw.hasPrefix("http://") || raw.hasPrefix("https://") || raw.hasPrefix("ftp://") || raw.hasPrefix("www.")
            guard explicit || singleToken else { continue }
            if seen.insert(url.absoluteString).inserted {
                out.append(url)
                if out.count == limit { break }
            }
        }
        return out
    }

    /// "youtube.com/watch?v=…" style label for menus and notifications.
    public static func short(_ url: URL, max: Int = 60) -> String {
        var s = (url.host ?? "") + url.path
        if s.hasPrefix("www.") { s.removeFirst(4) }
        if let q = url.query, !q.isEmpty { s += "?" + q }
        return s.count > max ? String(s.prefix(max - 1)) + "…" : s
    }
}
