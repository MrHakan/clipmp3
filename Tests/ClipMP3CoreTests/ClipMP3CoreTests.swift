import Foundation
import Testing
@testable import ClipMP3Core

@Suite struct LinksTests {
    @Test func findsLinksInText() {
        let text = "watch https://www.youtube.com/watch?v=abc&list=PL1 and https://example.com/a.zip, mail me@x.com"
        #expect(Links.extract(from: text).map(\.absoluteString) ==
            ["https://www.youtube.com/watch?v=abc&list=PL1", "https://example.com/a.zip"])
    }

    @Test func dedupesAndKeepsOrder() {
        let text = "https://b.com/x\nhttps://a.com/y\nhttps://b.com/x"
        #expect(Links.extract(from: text).map(\.host) == ["b.com", "a.com"])
    }

    @Test func bareDomainOnlyWhenWholeClipboard() {
        #expect(Links.extract(from: "youtu.be/jNQXAC9IVRw").first?.host == "youtu.be")
        #expect(Links.extract(from: "see youtu.be/jNQXAC9IVRw later").isEmpty)
    }

    @Test func ignoresNonLinks() {
        #expect(Links.extract(from: "").isEmpty)
        #expect(Links.extract(from: "just some words").isEmpty)
        #expect(Links.extract(from: "file:///etc/passwd").isEmpty)
    }
}

@Suite struct PlannerTests {
    let yt = URL(string: "https://www.youtube.com/watch?v=abc")!

    @Test func routesFilesByExtension() {
        #expect(Planner.route(for: URL(string: "https://x.org/releases/app.DMG")!) == .file)
        #expect(Planner.route(for: URL(string: "https://x.org/doc.pdf?dl=1")!) == .file)
        #expect(Planner.route(for: yt) == .media)
        #expect(Planner.route(for: URL(string: "https://soundcloud.com/a/b")!) == .media)
    }

    @Test func playlistRules() {
        let list = URL(string: "https://www.youtube.com/watch?v=abc&list=PL59FEE129ADFF2B12")!
        let mix = URL(string: "https://www.youtube.com/watch?v=abc&list=RDabc")!
        #expect(Planner.wantsPlaylist(list, wholePlaylists: true))
        #expect(!Planner.wantsPlaylist(list, wholePlaylists: false))
        #expect(!Planner.wantsPlaylist(mix, wholePlaylists: true))
        #expect(Planner.wantsPlaylist(URL(string: "https://soundcloud.com/a/sets/b?list=RDx")!, wholePlaylists: true))
    }

    @Test func audioArguments() {
        let a = Planner.ytdlpArguments(url: yt, mode: .audio, folder: "/tmp/M", partial: "/tmp/P", wholePlaylists: true)
        #expect(a.contains("mp3") && a.contains("-x") && a.contains("--yes-playlist"))
        #expect(a.contains("home:/tmp/M") && a.contains("temp:/tmp/P"))   // unfinished pieces stay out of Music/
        #expect(Array(a.suffix(2)) == ["--", yt.absoluteString])   // a URL can never become an option
    }

    @Test func videoArguments() {
        let a = Planner.ytdlpArguments(url: yt, mode: .video, folder: "/tmp/V", partial: "/tmp/P", wholePlaylists: false)
        #expect(a.contains("--merge-output-format") && a.contains("--no-playlist") && !a.contains("-x"))
    }

    @Test func fileArguments() {
        let u = URL(string: "https://x.org/a.zip")!
        let a = Planner.aria2Arguments(url: u, folder: "/tmp/F")
        #expect(a.contains("16") && Array(a.suffix(2)) == ["--", u.absoluteString])
        #expect(a.contains("--follow-torrent=false") && a.contains("--follow-metalink=false"))   // never joins a swarm
        #expect(Array(Planner.curlArguments(url: u, folder: "/tmp/F").suffix(2)) == ["--", u.absoluteString])
    }
}

@Suite struct OutputTests {
    @Test func parsesYtdlpLines() {
        #expect(Output.parse("CMP3_FILE /a/b c.mp3") == .file("/a/b c.mp3"))
        #expect(Output.parse("CMP3_PROG  45.3%|2|10|Song | Live") ==
            .progress(percent: 45.3, index: 2, count: 10, title: "Song | Live"))
        #expect(Output.parse("CMP3_PROG   0.4%|NA|NA|Me at the zoo") ==
            .progress(percent: 0.4, index: nil, count: nil, title: "Me at the zoo"))
        #expect(Output.parse("[youtube] abc: Downloading webpage") == .other)
    }

    @Test func parsesAria2Lines() {
        #expect(Output.parse("617676|OK  |   264MiB/s|100|/x/big.bin") == .file("/x/big.bin"))
        #expect(Output.parse("49fbaf|ERR |        n/a|  -|http://x/nope.bin") == .other)
        #expect(Output.parse("[#2089b0 400KiB/33MiB(12%) CN:16 DL:115KiB ETA:4m51s]") ==
            .progress(percent: 12, index: nil, count: nil, title: nil))
    }

    @Test func summarisesErrors() {
        #expect(Output.errorSummary(["[youtube] x: Downloading", "ERROR: [youtube] dQw4w9WgXcQ: Video unavailable"]) == "Video unavailable")
        #expect(Output.errorSummary(["Exception: [A.cc:351] errorCode=3 URI=http://x", "  -> [B.cc:219] errorCode=3 Resource not found", "49fbaf|ERR |n/a|-|x"]) == "Resource not found")
        #expect(Output.errorSummary(["curl: (22) The requested URL returned error: 404"]) == "(22) The requested URL returned error: 404")
        #expect(Output.isUnsupported(["ERROR: Unsupported URL: https://example.com/"]))
        #expect(Output.isUnsupported(["WARNING: [generic] URL could be a direct video link, returning it as such."]))
        let broken = "ERROR: [youtube] abc: Unable to extract player; please report this issue on  https://github.com/yt-dlp/yt-dlp/issues"
        #expect(Output.errorSummary([broken]) == "Unable to extract player")
        #expect(Output.suggestsUpdate([broken]))
        #expect(!Output.suggestsUpdate(["ERROR: [youtube] abc: Video unavailable"]))
    }

    @Test func recognisesWebPages() {
        #expect(Output.looksLikeHTML(Data("\u{FEFF}\n <!DOCTYPE html><html>".utf8)))
        #expect(Output.looksLikeHTML(Data("<html lang=en>".utf8)))
        #expect(!Output.looksLikeHTML(Data([0x50, 0x4B, 0x03, 0x04, 0xFF, 0xFE])))
        #expect(!Output.looksLikeHTML(Data()))
    }

    @Test func splitsLinesAcrossChunksAndCarriageReturns() {
        let s = LineSplitter(maxLine: 64)
        #expect(s.feed(Data("a\rb\nhal".utf8)) == ["a", "b"])
        #expect(s.feed(Data("f ✓\n".utf8)) == ["half ✓"])
        #expect(s.feed(Data(repeating: 0x41, count: 100)).isEmpty)   // runaway line is dropped…
        #expect(s.flush() == nil)                                      // …not kept in memory
    }

    @Test func tailIsBounded() {
        var t = Tail(capacity: 3)
        for i in 0..<1000 { t.push("\(i)") }
        #expect(t.lines == ["997", "998", "999"])
    }

    @Test func childEnvironmentFindsHomebrew() {
        let env = Tools.environment(base: ["PATH": "/usr/bin"])
        #expect(env["PATH"]!.hasPrefix("/opt/homebrew/bin:"))
        #expect(env["LC_ALL"] == "en_US.UTF-8")
    }
}

@Suite struct FileNameTests {
    @Test func uniqueNames() {
        let taken: Set<String> = ["a.zip", "a (1).zip", "README"]
        #expect(FileNames.unique("b.zip") { taken.contains($0) } == "b.zip")
        #expect(FileNames.unique("a.zip") { taken.contains($0) } == "a (2).zip")
        #expect(FileNames.unique("README") { taken.contains($0) } == "README (1)")
    }

    @Test func stableIDs() {
        let u = URL(string: "https://x.org/a.zip")!
        #expect(FileNames.stableID(u) == FileNames.stableID(URL(string: "https://x.org/a.zip")!))
        #expect(FileNames.stableID(u) != FileNames.stableID(URL(string: "https://x.org/b.zip")!))
    }
}

@Suite struct PermissionTests {
    @Test func explainsMissingFolderAccess() {
        let msg = Output.errorSummary(["ERROR: [Errno 1] Operation not permitted: '/Users/x/Downloads/ClipMP3/Music'"])
        #expect(msg.contains("Files and Folders"))
    }
}
