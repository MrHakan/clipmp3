import Foundation

public enum Mode: String, Sendable {
    case audio, video
}

public enum Route: Equatable, Sendable {
    /// Page on a site yt-dlp understands (YouTube, SoundCloud, Vimeo, X, … ~1800 sites).
    case media
    /// Plain file: downloaded as-is with aria2c (16 connections) or curl.
    case file
}

/// Decides how a link is downloaded and builds the command lines. Pure and unit-tested.
public enum Planner {
    static let fileExtensions: Set<String> = [
        // archives & installers
        "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst", "dmg", "pkg", "iso", "img", "exe", "msi",
        "apk", "xapk", "ipa", "deb", "rpm", "appimage", "jar", "bin", "torrent",
        // documents
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "epub", "mobi", "csv", "txt", "rtf",
        // media files linked directly
        "mp3", "m4a", "flac", "wav", "ogg", "opus", "aac", "mp4", "m4v", "mkv", "mov", "avi", "webm", "wmv",
        // images & fonts
        "jpg", "jpeg", "png", "gif", "webp", "heic", "svg", "psd", "tif", "tiff", "ttf", "otf", "woff2",
    ]

    public static func route(for url: URL) -> Route {
        fileExtensions.contains(url.pathExtension.lowercased()) ? .file : .media
    }

    static func isYouTube(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
    }

    /// YouTube "Mix"/radio lists (RD…, UL…) are endless auto-generated queues, never a real playlist.
    public static func wantsPlaylist(_ url: URL, wholePlaylists: Bool) -> Bool {
        guard wholePlaylists else { return false }
        if isYouTube(url),
           let list = URLComponents(url: url, resolvingAgainstBaseURL: false)?
               .queryItems?.first(where: { $0.name == "list" })?.value,
           list.hasPrefix("RD") || list.hasPrefix("UL") {
            return false
        }
        return true
    }

    /// Output template: playlists get their own folder and track numbers, single links don't.
    public static let outputTemplate = "%(playlist_title|.)s/%(playlist_index&{} - |)s%(title).180B.%(ext)s"
    public static let progressTemplate =
        "download:CMP3_PROG %(progress._percent_str)s|%(info.playlist_index)s|%(info.n_entries)s|%(info.title)s"

    public static func ytdlpArguments(url: URL, mode: Mode, folder: String, wholePlaylists: Bool) -> [String] {
        var a: [String]
        switch mode {
        case .audio:
            a = ["-f", "ba/b", "-x", "--audio-format", "mp3", "--audio-quality", "0"]
        case .video:
            a = ["-f", "bv*+ba/b", "-S", "vcodec:h264,lang,quality,res,fps,hdr:12,acodec:aac",
                 "--merge-output-format", "mp4", "--remux-video", "mp4"]
        }
        a += [
            "--embed-metadata", "--embed-thumbnail",
            "-N", "8", "--no-mtime", "--ignore-errors",
            wantsPlaylist(url, wholePlaylists: wholePlaylists) ? "--yes-playlist" : "--no-playlist",
            "-P", folder, "-o", outputTemplate,
            "--print", "after_move:CMP3_FILE %(filepath)s",
            "--progress", "--newline", "--progress-template", progressTemplate,
            "--", url.absoluteString,
        ]
        return a
    }

    public static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// IDM-style segmented download: 16 connections, resumable via aria2's control file.
    public static func aria2Arguments(url: URL, folder: String) -> [String] {
        ["-x", "16", "-s", "16", "-k", "1M", "--file-allocation=none", "--auto-file-renaming=true",
         "--max-tries=5", "--retry-wait=2", "--console-log-level=warn", "--summary-interval=1",
         "--download-result=full", "-U", userAgent, "-d", folder, "--", url.absoluteString]
    }

    public static func curlArguments(url: URL, folder: String) -> [String] {
        ["-fL", "--retry", "3", "-sS", "-OJ", "--output-dir", folder, "-A", userAgent,
         "-w", "CMP3_FILE %{filename_effective}\n", "--", url.absoluteString]
    }
}
