import Foundation

/// Parses the line-by-line output of yt-dlp, aria2c and curl.
public enum Output {
    public enum Event: Equatable {
        case progress(percent: Double, index: Int?, count: Int?, title: String?)
        case file(String)
        case other
    }

    public static func parse(_ line: String) -> Event {
        if line.hasPrefix("CMP3_FILE ") {
            return .file(String(line.dropFirst(10)))
        }
        if line.hasPrefix("CMP3_PROG ") {
            let parts = line.dropFirst(10).split(separator: "|", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            let pct = Double(parts[0].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")) ?? 0
            func int(_ i: Int) -> Int? { parts.count > i ? Int(parts[i]) : nil }
            let title = parts.count > 3 && parts[3] != "NA" && !parts[3].isEmpty ? parts[3] : nil
            return .progress(percent: pct, index: int(1), count: int(2), title: title)
        }
        // aria2c result table row: "617676|OK  |   264MiB/s|100|/path/to/file"
        let cols = line.split(separator: "|", maxSplits: 4, omittingEmptySubsequences: false)
        if cols.count == 5, cols[0].count == 6, cols[1].trimmingCharacters(in: .whitespaces) == "OK" {
            return .file(String(cols[4]))
        }
        // aria2c readout: "[#2089b0 400KiB/33MiB(1%) CN:16 DL:115KiB ETA:4m51s]"
        if line.hasPrefix("[#"), let open = line.firstIndex(of: "("),
           let close = line[open...].range(of: "%)"),
           let pct = Double(line[line.index(after: open)..<close.lowerBound]) {
            return .progress(percent: pct, index: nil, count: nil, title: nil)
        }
        return .other
    }

    /// yt-dlp has no media for this link: either an unknown page, or a direct link to some other file.
    public static func isUnsupported(_ lines: [String]) -> Bool {
        lines.contains { $0.contains("Unsupported URL") || $0.contains("URL could be a direct video link") }
    }

    /// Failures that usually mean the site changed and yt-dlp has to be updated.
    public static func suggestsUpdate(_ lines: [String]) -> Bool {
        let signs = ["please report this issue on", "HTTP Error 403", "nsig extraction failed", "Requested format is not available"]
        return lines.contains { line in signs.contains { line.contains($0) } }
    }

    /// True when a downloaded "file" is really a web page (expired link, login wall, plain page).
    public static func looksLikeHTML(_ head: Data) -> Bool {
        let start = String(decoding: head.prefix(512), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}"))).lowercased()
        return start.hasPrefix("<!doctype html") || start.hasPrefix("<html")
    }

    /// One short, human sentence for a failure notification.
    public static func errorSummary(_ lines: [String]) -> String {
        let isError: (String) -> Bool = {
            $0.hasPrefix("ERROR:") || $0.contains("errorCode=") || $0.hasPrefix("curl:")
        }
        var s = lines.last(where: isError)
            ?? lines.last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
            ?? "Unknown error"
        s = s.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("ERROR: ") { s.removeFirst(7) }
        if let r = s.range(of: #"errorCode=\d+ "#, options: .regularExpression) { s = String(s[r.upperBound...]) }
        // "[youtube] dQw4w9WgXcQ: Video unavailable" -> "Video unavailable"
        if let r = s.range(of: #"^\[[^\]]+\] [^:\s]+: "#, options: .regularExpression) { s.removeSubrange(r) }
        if s.hasPrefix("curl: ") { s.removeFirst(6) }
        if let r = s.range(of: "; please report this issue on") { s = String(s[..<r.lowerBound]) }
        if s.localizedCaseInsensitiveContains("Operation not permitted") {
            return "No access to the download folder. Allow it in System Settings → Privacy & Security → Files and Folders → ClipMP3."
        }
        return s.count > 200 ? String(s.prefix(199)) + "…" : s
    }
}

/// Splits a byte stream into lines on \n or \r (progress bars use \r). Bounded: a runaway line is dropped.
public final class LineSplitter {
    private var buffer = Data()
    private let maxLine: Int

    public init(maxLine: Int = 16_384) { self.maxLine = maxLine }

    public func feed(_ data: Data) -> [String] {
        buffer.append(data)
        var lines: [String] = []
        var start = buffer.startIndex
        var i = start
        while i < buffer.endIndex {
            let byte = buffer[i]
            if byte == 0x0A || byte == 0x0D {
                if i > start { lines.append(String(decoding: buffer[start..<i], as: UTF8.self)) }
                start = i + 1
            }
            i += 1
        }
        buffer = start < buffer.endIndex ? Data(buffer[start...]) : Data()
        if buffer.count > maxLine { buffer = Data() }
        return lines
    }

    public func flush() -> String? {
        defer { buffer = Data() }
        return buffer.isEmpty ? nil : String(decoding: buffer, as: UTF8.self)
    }
}

/// Keeps only the last N lines of a process's output (for error messages).
public struct Tail {
    public private(set) var lines: [String] = []
    public let capacity: Int

    public init(capacity: Int = 40) { self.capacity = capacity }

    public mutating func push(_ line: String) {
        lines.append(line)
        if lines.count > capacity { lines.removeFirst(lines.count - capacity) }
    }
}
