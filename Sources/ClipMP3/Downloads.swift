import Foundation
import ClipMP3Core

final class Job {
    let id: Int
    let url: URL
    let mode: Mode
    var route: Route
    var title: String?
    var percent: Double = 0
    var index: Int?
    var count: Int?
    var files: [String] = []
    var tail = Tail()
    var process: Process?
    var cancelled = false

    init(id: Int, url: URL, mode: Mode) {
        self.id = id
        self.url = url
        self.mode = mode
        route = Planner.route(for: url)
    }

    var key: String { "job-\(id)" }
    var kind: String { route == .file ? "File" : (mode == .audio ? "MP3" : "Video") }
    var label: String { title ?? Links.short(url, max: 40) }
}

/// Runs each download as a short-lived child process (yt-dlp / aria2c / curl). The app itself never
/// holds downloaded data: memory used by a download is returned to the system when its process exits.
final class DownloadManager {
    struct Recent { let title: String; let path: String }

    private(set) var running: [Job] = []
    private(set) var queued: [Job] = []
    private(set) var recent: [Recent] = []
    var onChange: (() -> Void)?

    private let notifier: Notifier
    private let maxConcurrent = 3
    private let maxRecent = 8
    private var nextID = 1
    private let io = DispatchQueue(label: "clipmp3.io", qos: .utility, attributes: .concurrent)

    init(notifier: Notifier) { self.notifier = notifier }

    var isBusy: Bool { !running.isEmpty || !queued.isEmpty }

    func enqueue(_ urls: [URL], mode: Mode) {
        var added: [Job] = []
        for url in urls {
            if (running + queued + added).contains(where: { $0.url == url && $0.mode == mode }) { continue }
            let job = Job(id: nextID, url: url, mode: mode)
            nextID += 1
            added.append(job)
        }
        guard let first = added.first else { return }
        queued += added
        // One "started" notice per paste, not one per link.
        if added.count == 1 {
            notifier.post(id: first.key, title: "Downloading \(first.kind)…", body: Links.short(first.url))
        } else {
            notifier.post(id: "batch-\(first.id)", title: "Downloading \(added.count) links…",
                          body: added.prefix(3).map { Links.short($0.url, max: 36) }.joined(separator: ", "))
        }
        pump()
        onChange?()
    }

    func cancelAll() {
        for job in queued { notifier.remove(id: job.key) }
        queued.removeAll()
        for job in running {
            job.cancelled = true
            if let p = job.process, p.isRunning {
                kill(childrenOf: p.processIdentifier)
                p.terminate()
            }
        }
        onChange?()
    }

    // MARK: - Pipeline

    private func pump() {
        while running.count < maxConcurrent, !queued.isEmpty {
            let job = queued.removeFirst()
            running.append(job)
            if job.route == .file { startFile(job) } else { startMedia(job) }
        }
    }

    private func startMedia(_ job: Job) {
        guard let ytdlp = Tools.find("yt-dlp") else {
            return finish(job, error: "yt-dlp is not installed. Choose “Install / Update Download Tools” in the ClipMP3 menu.")
        }
        let folder = Settings.shared.folder(job.mode == .audio ? "Music" : "Video")
        let args = Planner.ytdlpArguments(url: job.url, mode: job.mode, folder: folder.path,
                                          wholePlaylists: Settings.shared.wholePlaylists)
        run(ytdlp, args, in: folder, job: job) { [weak self] status in
            guard let self else { return }
            if job.cancelled || !job.files.isEmpty || status == 0 {
                self.finish(job)
            } else if Output.isUnsupported(job.tail.lines) {
                job.route = .file            // not a media page: fetch the URL itself, IDM-style
                job.tail = Tail()
                self.startFile(job)
            } else {
                self.finish(job, error: Output.errorSummary(job.tail.lines))
            }
        }
    }

    /// Each file downloads into its own Files/.partial/<id>/ folder, so parallel downloads of
    /// same-named files can't collide; the finished file is then moved next to the others under a
    /// unique name (on the main thread, so the name check can't race).
    private func startFile(_ job: Job) {
        let folder = Settings.shared.folder("Files")
        let partial = folder.appendingPathComponent(".partial/\(FileNames.stableID(job.url))", isDirectory: true)
        let (exe, args): (String, [String])
        if let aria2 = Tools.find("aria2c") {
            (exe, args) = (aria2, Planner.aria2Arguments(url: job.url, folder: partial.path))
        } else {
            (exe, args) = ("/usr/bin/curl", Planner.curlArguments(url: job.url, folder: partial.path))
        }
        job.files = []
        run(exe, args, in: partial, job: job) { [weak self] status in
            guard let self else { return }
            let fm = FileManager.default
            if job.cancelled {
                try? fm.removeItem(at: partial)
                return self.finish(job)
            }
            guard status == 0 else {
                return self.finish(job, error: Output.errorSummary(job.tail.lines))   // partial kept for resume
            }
            job.files = job.files.compactMap { path in
                let src = URL(fileURLWithPath: path)
                let name = FileNames.unique(src.lastPathComponent) {
                    fm.fileExists(atPath: folder.appendingPathComponent($0).path)
                }
                let dst = folder.appendingPathComponent(name)
                return (try? fm.moveItem(at: src, to: dst)) != nil ? dst.path : nil
            }
            try? fm.removeItem(at: partial)
            rmdir(partial.deletingLastPathComponent().path)   // drops .partial/ only when empty
            self.finish(job)
        }
    }

    private func finish(_ job: Job, error: String? = nil) {
        running.removeAll { $0 === job }
        job.process = nil
        let folder = job.files.first.map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
        for path in job.files.suffix(maxRecent) {
            recent.insert(Recent(title: URL(fileURLWithPath: path).lastPathComponent, path: path), at: 0)
        }
        if recent.count > maxRecent { recent.removeLast(recent.count - maxRecent) }

        if job.cancelled {
            notifier.remove(id: job.key)
        } else if !job.files.isEmpty {
            let n = job.files.count
            let name = URL(fileURLWithPath: job.files[0]).lastPathComponent
            let total = job.count ?? n
            let title = n < total ? "Downloaded \(n) of \(total) ✓" : (n > 1 ? "Downloaded \(n) files ✓" : "Downloaded ✓")
            let body = n > 1 ? "\(URL(fileURLWithPath: folder ?? "").lastPathComponent)/ · \(name)…" : name
            notifier.post(id: job.key, title: title, body: body, reveal: n > 1 ? folder : job.files[0], sound: true)
        } else if let error {
            Log.failure(url: job.url, lines: job.tail.lines)
            notifier.post(id: job.key, title: "Download failed", body: "\(error)\n\(Links.short(job.url))", sound: true)
        } else {
            notifier.post(id: job.key, title: "Already downloaded ✓", body: job.label)
        }
        pump()
        if !isBusy { Memory.relieve() }
        onChange?()
    }

    // MARK: - Process plumbing

    /// One blocking reader per running download (max 3). Output is split into lines and parsed;
    /// only the last 40 lines are kept, so a long playlist can't grow memory.
    private func run(_ exe: String, _ args: [String], in folder: URL, job: Job, completion: @escaping (Int32) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.environment = Tools.environment()
        p.currentDirectoryURL = folder
        p.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try p.run()
        } catch {
            job.tail.push("ERROR: \(error.localizedDescription)")
            DispatchQueue.main.async { completion(-1) }
            return
        }
        job.process = p
        let reader = pipe.fileHandleForReading
        io.async { [weak self] in
            let splitter = LineSplitter()
            while true {
                let data = reader.availableData
                if data.isEmpty { break }
                let lines = splitter.feed(data)
                if !lines.isEmpty { DispatchQueue.main.async { self?.consume(lines, job) } }
            }
            let rest = splitter.flush()
            p.waitUntilExit()
            try? reader.close()
            let status = p.terminationStatus
            DispatchQueue.main.async {
                if let rest { self?.consume([rest], job) }
                completion(status)
            }
        }
    }

    private func consume(_ lines: [String], _ job: Job) {
        var changed = false
        for line in lines {
            switch Output.parse(line) {
            case let .progress(percent, index, count, title):
                job.percent = percent
                job.index = index ?? job.index
                job.count = count ?? job.count
                if let title { job.title = title }
                changed = true
            case let .file(path):
                job.files.append(path.hasPrefix("/") ? path : (job.process?.currentDirectoryURL?.path ?? "") + "/" + path)
            case .other:
                job.tail.push(line)
            }
        }
        if changed { onChange?() }
    }

    /// yt-dlp spawns ffmpeg; stop the children too so a cancel leaves nothing running.
    private func kill(childrenOf pid: Int32) {
        let pkill = Process()
        pkill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        pkill.arguments = ["-TERM", "-P", String(pid)]
        try? pkill.run()
        pkill.waitUntilExit()
    }

    // MARK: - Engine maintenance

    func updateTools(completion: @escaping (Bool, String) -> Void) {
        let command: String
        if let brew = Tools.find("brew") {
            command = "\"\(brew)\" install yt-dlp ffmpeg aria2 deno && \"\(brew)\" upgrade yt-dlp"
        } else if let ytdlp = Tools.find("yt-dlp") {
            command = "\"\(ytdlp)\" -U"
        } else {
            return completion(false, "Homebrew not found — see https://brew.sh")
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        p.environment = Tools.environment()
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { proc in
            let ok = proc.terminationStatus == 0
            DispatchQueue.main.async { completion(ok, ok ? "yt-dlp, ffmpeg and aria2 are up to date." : "Update failed (exit \(proc.terminationStatus)).") }
        }
        do { try p.run() } catch { completion(false, error.localizedDescription) }
    }
}

/// Gives freed heap pages back to macOS. Called whenever ClipMP3 goes idle, so a burst of
/// downloads can't leave the app sitting on memory it no longer uses.
enum Memory {
    static func relieve() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}

/// Failures are appended to ~/Library/Logs/ClipMP3.log (kept under 512 KB) for troubleshooting.
enum Log {
    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ClipMP3.log")

    static func failure(url link: URL, lines: [String]) {
        let fm = FileManager.default
        if let size = (try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 512_000 {
            try? fm.removeItem(at: url)
        }
        let text = "\(ISO8601DateFormatter().string(from: Date())) FAILED \(link.absoluteString)\n"
            + lines.suffix(15).map { "  " + $0 }.joined(separator: "\n") + "\n"
        guard let data = text.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
