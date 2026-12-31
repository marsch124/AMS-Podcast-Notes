import Foundation
import AVFoundation
import Observation
import PodcastCore

/// The chapters and the text of the episode in the player. Chapters come from the best place there is: the sound file
/// on this iPhone, the feed, the feed's chapter file (fetched from the show's address), the times in the text.
@MainActor @Observable
final class EpisodeFacts {
    private(set) var episodeID: String?
    private(set) var chapters: [Chapter] = []
    private(set) var text = ShowText("")
    /// A video: only its sound is played.
    private(set) var isVideo = false
    private let feeds: Feeds
    private let downloads: Downloads
    init(feeds: Feeds, downloads: Downloads) { self.feeds = feeds; self.downloads = downloads }

    /// Asked by the player's page: at its opening, for a new episode, and when its file or its length has become known.
    func look(_ e: EpisodeMark, duration: Double) async {
        let listed = feeds.episode(e.id), id = e.id
        if episodeID != id { episodeID = id; chapters = []; text = ShowText("") }
        isVideo = listed?.isVideo ?? false
        if Store.isSample {
            text = ShowText(Sample.text(for: listed), duration: duration)
            chapters = Chapters.fromText(text, duration: duration)
            return
        }
        guard !Engine.isQuiet else { return }
        let raw = await Feeds.text(showID: e.showID, key: e.key) ?? listed?.about ?? ""
        let read = await Task.detached(priority: .userInitiated) { ShowText(raw, duration: duration) }.value
        guard episodeID == id, !Task.isCancelled else { return }
        text = read
        func take(_ found: [Chapter]) -> Bool {
            let list = Chapters.tidy(found, duration: duration)
            guard !list.isEmpty, episodeID == id, !Task.isCancelled else { return false }
            if chapters != list { chapters = list }
            return true
        }
        if let file = downloads.localFile(for: id), take(await ChapterFile.inside(file)) { return }
        if take(listed?.chapters ?? []) { return }
        // What the text says stands there until the show's own chapter file has come.
        if chapters.isEmpty { _ = take(Chapters.fromText(read, duration: duration)) }
        if let address = listed?.chapterFile { _ = take(await ChapterFile.fetch(address)) }
    }
}

enum ChapterFile {
    /// The chapters inside the sound file: an mp3's opening tag, or an m4a's chapter track.
    static func inside(_ file: URL) async -> [Chapter] {
        let tag = await Task.detached(priority: .utility) { () -> [Chapter] in
            guard let h = try? FileHandle(forReadingFrom: file) else { return [] }
            defer { try? h.close() }
            guard let head = try? h.read(upToCount: 10) else { return [] }
            let size = Chapters.id3Size(head)
            // The tag can hold large pictures; past 60 MB it is no opening tag.
            guard size > 10, size < 60_000_000, let rest = try? h.read(upToCount: size - 10) else { return [] }
            return Chapters.id3(head + rest)
        }.value
        if !tag.isEmpty { return tag }
        let asset = AVURLAsset(url: file)
        guard let locale = try? await asset.load(.availableChapterLocales).first,
              let groups = try? await asset.loadChapterMetadataGroups(withTitleLocale: locale, containingItemsWithCommonKeys: []) else { return [] }
        var out: [Chapter] = []
        for g in groups {
            let title = AVMetadataItem.metadataItems(from: g.items, filteredByIdentifier: .commonIdentifierTitle).first
            out.append(Chapter(start: g.timeRange.start.seconds, title: (try? await title?.load(.stringValue)) ?? ""))
        }
        return out
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10; c.timeoutIntervalForResource = 20
        return URLSession(configuration: c)
    }()
    /// From the show's address; kept on this device, for when there is no internet.
    static func fetch(_ address: String) async -> [Chapter] {
        let kept = Engine.folder("Chapters").appendingPathComponent(Engine.fileKey(address) + ".json")
        if let url = URL(string: address), let (data, response) = try? await session.data(from: url), data.count < 3_000_000,
           (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true {
            let list = Chapters.json(data)
            if !list.isEmpty { LocalFile.write(list, to: kept); return list }
        }
        return await Task.detached(priority: .utility) { LocalFile.read([Chapter].self, kept) ?? [] }.value
    }
}

/// Takes the sound out of a video file, as it is (nothing is made anew, so every time stays the same).
enum VideoSound {
    /// False: the file holds no picture, or it could not be done; then the file stays as it is.
    static func takeOut(_ video: URL, into dest: URL) async -> Bool {
        let asset = AVURLAsset(url: video)
        guard let pictures = try? await asset.loadTracks(withMediaType: .video), !pictures.isEmpty, let sound = try? await asset.loadTracks(withMediaType: .audio).first,
              let part = try? await sound.load(.timeRange) else { return false }
        let only = AVMutableComposition()
        guard let track = only.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid), (try? track.insertTimeRange(part, of: sound, at: part.start)) != nil,
              let job = AVAssetExportSession(asset: only, presetName: AVAssetExportPresetPassthrough) else { return false }
        try? FileManager.default.removeItem(at: dest)
        do { try await job.export(to: dest, as: .m4a) } catch { try? FileManager.default.removeItem(at: dest); return false }
        // Only a whole one counts. Its pictures may run on longer than its sound.
        let made = await ClipCutter.length(dest)
        guard made > 0, abs(made - part.end.seconds) < 1 else { try? FileManager.default.removeItem(at: dest); return false }
        return true
    }
}
