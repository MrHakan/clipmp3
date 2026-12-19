import Foundation

/// Locates the download engines. GUI apps start with a minimal PATH, so look where Homebrew & co. install.
public enum Tools {
    public static var searchPath: [String] {
        ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin", "/opt/local/bin", "/usr/bin", "/bin"]
    }

    public static func find(_ name: String) -> String? {
        searchPath.map { $0 + "/" + name }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Child environment: full PATH (yt-dlp needs ffmpeg + deno) and UTF-8 for non-ASCII titles.
    public static func environment(base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var env = base
        env["PATH"] = (searchPath + [base["PATH"] ?? ""]).filter { !$0.isEmpty }.joined(separator: ":")
        env["LANG"] = "en_US.UTF-8"
        env["LC_ALL"] = "en_US.UTF-8"
        env["PYTHONIOENCODING"] = "utf-8"
        env["PYTHONUNBUFFERED"] = "1"
        return env
    }
}

public enum FileNames {
    /// Stable short id for a URL (FNV-1a), used for the per-download ".partial/<id>" folder so a
    /// re-download of the same link resumes from aria2's control file.
    public static func stableID(_ url: URL) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in url.absoluteString.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return String(hash, radix: 16)
    }

    /// "file.zip" -> "file (1).zip", "file (2).zip", … until `exists` says the name is free.
    public static func unique(_ name: String, exists: (String) -> Bool) -> String {
        guard exists(name) else { return name }
        let ext = (name as NSString).pathExtension
        let stem = (name as NSString).deletingPathExtension
        var n = 1
        while true {
            let candidate = ext.isEmpty ? "\(stem) (\(n))" : "\(stem) (\(n)).\(ext)"
            if !exists(candidate) { return candidate }
            n += 1
        }
    }
}
