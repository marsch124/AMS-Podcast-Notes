import Foundation
import Observation
import PodcastCore

/// The episodes' audio files on this device (Application Support, never in iCloud, never in a backup).
/// Fetched by a background session, so a file keeps loading while the app is closed and carries on where it
/// stopped. What is loading and what is here is written down (`downloads.json`) and survives every start.
@MainActor @Observable
final class Downloads {
    /// What the audio files on this device take, in bytes.
    private(set) var bytesUsed: Int64 = 0

    /// One episode's file as this device knows it.
    private struct Entry: Codable, Sendable {
        var file: String
        var audio: String
        /// Fetched by itself (Wi-Fi only) — not by his tap.
        var auto: Bool
        var here = false
        var failed: String?
        var addedAt = Date()
        /// The file could not be opened and was fetched once more already (never in a loop).
        var again: Bool?
        /// It came by itself and may use the mobile network (Settings: never, small, always).
        var mobile: Bool?
        /// Small enough for "small".
        var small: Bool?
        /// A video file was looked at: its sound was taken out, or it has no picture.
        var slim: Bool?
    }

    private var states: [String: DownloadState] = [:]
    @ObservationIgnored private var entries: [String: Entry] = [:]
    @ObservationIgnored private var tasks: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private var session: URLSession?
    @ObservationIgnored private var courier: DownloadCourier?
    @ObservationIgnored private var listeners: [() -> Void] = []
    /// Asked before a played file is removed: is it loaded in the player right now?
    @ObservationIgnored var isInUse: ((String) -> Bool)?
    /// iOS hands this over when it woke the app for finished downloads; called when all are taken in.
    @ObservationIgnored static var backgroundDone: (() -> Void)?

    private let store: Store
    private static let sessionName = StoreFiles.bundleID + ".downloads"
    private var indexURL: URL { StoreFiles.localRoot().appendingPathComponent("downloads.json") }
    nonisolated static var folder: URL { Engine.folder("Episodes") }
    nonisolated static var resumeFolder: URL { Engine.folder("Resume") }

    init(store: Store) {
        self.store = store
        if Store.isSample, !LaunchArg.has("-empty") { bytesUsed = 412_000_000 }
        guard Engine.plays else { return }
        switch LocalFile.look([String: Entry].self, indexURL) {
        case .value(let known): takeIn(known)
        case .absent: break
        case .outOfReach:
            // The list is there but locked (a button woke the app on an iPhone not unlocked since it was switched
            // on): nothing is written over it, and it is read as soon as it opens.
            listOutOfReach = true
            Task { [weak self] in
                while let self, self.listOutOfReach {
                    try? await Task.sleep(for: .seconds(4))
                    switch LocalFile.look([String: Entry].self, self.indexURL) {
                    case .outOfReach: continue
                    case .value(let known): self.listOutOfReach = false; self.takeIn(known); self.save(); self.changed(); self.takeUpTasks()
                    case .absent: self.listOutOfReach = false; self.save(); self.takeUpTasks()
                    }
                }
            }
        }
        start()
        measure()
        watchMobile()
    }

    /// Settings › mobile network changed, here or on another device: what is on its way by itself follows.
    private func watchMobile() {
        let was = store.data.settings.mobileDownloads
        withObservationTracking { _ = store.data } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.watchMobile()
                if self.store.data.settings.mobileDownloads != was { self.followMobile() }
            }
        }
    }
    private func mayUseMobile(small: Bool) -> Bool {
        switch store.data.settings.mobileDownloads { case .never: false; case .small: small; case .always: true }
    }
    private func followMobile() {
        for (id, e) in entries where e.auto && !e.here && e.failed == nil && (e.mobile ?? false) != mayUseMobile(small: e.small ?? false) {
            tasks.removeValue(forKey: id)?.cancel()
            fetch(id: id, audio: e.audio, auto: true, small: e.small ?? false)
        }
    }

    /// True while the list of files could not be read yet: it must not be saved (that would wipe it).
    @ObservationIgnored private var listOutOfReach = false
    @ObservationIgnored private var isSlimming = false

    /// The list as it was written down; what happened since the start (in memory) stays.
    private func takeIn(_ known: [String: Entry]) {
        for (id, e) in known where entries[id] == nil {
            if e.here {
                guard FileManager.default.fileExists(atPath: Downloads.folder.appendingPathComponent(e.file).path) else { continue }
                entries[id] = e; states[id] = .here
            } else {
                entries[id] = e
                states[id] = e.failed.map { .failed($0) } ?? .loading(0)
            }
        }
    }

    // MARK: What the screens ask

    /// `episodeID` is `EpisodeMark.id` / `FeedEpisode.id`.
    func state(of episodeID: String) -> DownloadState {
        if Store.isSample {
            guard let i = store.data.queue.ids.firstIndex(of: episodeID) else { return .none }
            return i == 0 ? .here : i == 1 ? .loading(0.4) : .none
        }
        return states[episodeID] ?? .none
    }
    /// He tapped it: fetched on any network.
    func fetch(_ episode: FeedEpisode) { fetch(id: episode.id, audio: episode.audio, auto: false) }
    func remove(_ episodeID: String) {
        guard Engine.plays else { return }
        tasks.removeValue(forKey: episodeID)?.cancel()
        if let e = entries.removeValue(forKey: episodeID) { try? FileManager.default.removeItem(at: Downloads.folder.appendingPathComponent(e.file)) }
        try? FileManager.default.removeItem(at: Downloads.resumeFile(episodeID))
        SoundReader.forget(episodeID)
        states[episodeID] = nil
        changed()
    }
    /// Every episode file on this device goes (also of shows he removed, and what is still loading) — except
    /// the one in the player and any that a waiting note still needs for its sound.
    func removeAll() {
        guard Engine.plays else { return }
        let needed = Set(store.data.liveNotes.filter { $0.state == .waitingForSound || $0.state == .makingWords }.map(\.episodeID))
        func stays(_ id: String) -> Bool { needed.contains(id) || isInUse?(id) == true }
        let keptFiles = Set(entries.filter { stays($0.key) }.map(\.value.file))
        for id in Array(entries.keys) where !stays(id) { remove(id) }
        // Files nothing knows about any more.
        for f in (try? FileManager.default.contentsOfDirectory(at: Downloads.folder, includingPropertiesForKeys: nil)) ?? [] where !keptFiles.contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
        for f in (try? FileManager.default.contentsOfDirectory(at: Downloads.resumeFolder, includingPropertiesForKeys: nil)) ?? []
        where !entries.keys.contains(where: { Downloads.resumeFile($0) == f }) { try? FileManager.default.removeItem(at: f) }
        changed()
    }
    /// The audio file when it is on this device.
    func localFile(for episodeID: String) -> URL? {
        guard states[episodeID] == .here, let e = entries[episodeID] else { return nil }
        let url = Downloads.folder.appendingPathComponent(e.file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: What the other engine parts ask

    /// Told whenever a file arrived, failed or went (the note maker waits for episodes).
    func onChange(_ body: @escaping () -> Void) { listeners.append(body) }

    /// Fetches an episode's file. `auto`: by itself, so on Wi-Fi, and on the mobile network as Settings says; his own tap
    /// goes on any network and takes over a fetch that is waiting for Wi-Fi.
    func fetch(id: String, audio: String, auto: Bool, small: Bool = false) {
        guard Engine.plays, let session else { return }
        if states[id] == .here, localFile(for: id) != nil { return }
        if let running = tasks[id] {
            guard !auto, entries[id]?.auto == true else { return }
            running.cancel()        // waiting for Wi-Fi: start again on any network
            tasks[id] = nil
        }
        guard let url = URL(string: audio.trimmed), url.scheme?.hasPrefix("http") == true else {
            states[id] = .failed("This episode has no sound file to load.")
            return
        }
        var request = URLRequest(url: url)
        let mobile = !auto || mayUseMobile(small: small)
        request.allowsCellularAccess = mobile
        request.allowsExpensiveNetworkAccess = mobile
        // The iPhone's Low Data Mode is always respected by what comes by itself.
        request.allowsConstrainedNetworkAccess = !auto
        let resume = Downloads.resumeFile(id)
        let task: URLSessionDownloadTask
        // What was loaded before is carried on with — but only on the same kind of network it was asked for.
        if let data = try? Data(contentsOf: resume), entries[id]?.auto == auto, !auto || (entries[id]?.mobile ?? false) == mobile { task = session.downloadTask(withResumeData: data) }
        else { task = session.downloadTask(with: request) }
        try? FileManager.default.removeItem(at: resume)
        task.taskDescription = id
        tasks[id] = task
        entries[id] = Entry(file: entries[id]?.file ?? Downloads.fileName(id, address: url, kind: nil), audio: audio, auto: auto, again: entries[id]?.again, mobile: auto ? mobile : nil, small: auto ? small : nil)
        states[id] = .loading(0)
        task.resume()
        save()
    }

    /// A file that is here but cannot be opened (cut short, or not sound at all): it goes and is fetched again —
    /// once. False when that was tried before: then the episode itself is the trouble.
    /// Never a file that is in the player right now — unless the player itself asks (`evenInUse`).
    func fetchAgainOnce(_ id: String, evenInUse: Bool = false) -> Bool {
        guard Engine.plays, let e = entries[id], e.again != true, evenInUse || isInUse?(id) != true else { return false }
        tasks.removeValue(forKey: id)?.cancel()
        try? FileManager.default.removeItem(at: Downloads.folder.appendingPathComponent(e.file))
        try? FileManager.default.removeItem(at: Downloads.resumeFile(id))
        states[id] = nil
        entries[id]?.here = false
        entries[id]?.again = true
        fetch(id: id, audio: e.audio, auto: false)
        entries[id]?.again = true
        changed()
        return true
    }

    /// "Try again" on a note whose sound could not be cut: the "once" starts afresh, so that a new file is fetched.
    func mayFetchAgain(_ id: String) {
        guard entries[id]?.again == true else { return }
        entries[id]?.again = nil
        save()
    }
    /// Is this episode in the player right now?
    func isPlayingNow(_ id: String) -> Bool { isInUse?(id) == true }

    /// After a feed was read: the newest episodes he has not played come by themselves (Settings says how many).
    func fetchBySelf(show: Show, episodes: [FeedEpisode]) {
        guard Engine.plays, show.downloadsBySelf else { return }
        clearPlayed(show: show, episodes: episodes)
        let few = store.data.settings.downloadsPerShow, played = store.data.playedIDs(episodes.prefix(few), of: show)
        for e in AutoDownloads.wanted(episodes, played: played, addedAt: show.addedAt, count: store.data.settings.downloadsPerShow) {
            switch states[e.id] ?? .none {
            case .none, .failed: fetch(id: e.id, audio: e.audio, auto: true, small: MobileDownloads.small.allows(bytes: e.bytes, duration: e.duration, isVideo: e.isVideo))
            default: break
            }
        }
    }

    /// "This and all older played": files that came by themselves and have no mark of their own go. What he fetched
    /// himself, queued, plays, or what a note still needs stays.
    func clearPlayed(show: Show, episodes: [FeedEpisode]) {
        guard Engine.plays, !listOutOfReach, show.playedUpTo != nil else { return }
        let mine = episodes.filter { entries[$0.id]?.here == true && entries[$0.id]?.auto == true }
        guard !mine.isEmpty else { return }
        let waiting = Set(store.data.liveNotes.filter { $0.state == .waitingForSound || $0.state == .makingWords }.map(\.episodeID))
        for id in store.data.playedIDs(mine, of: show) where store.data.episode(id) == nil && !waiting.contains(id) && !store.data.queue.contains(id) && isInUse?(id) != true { remove(id) }
    }

    /// Played files go after a day; so do the files of a show he removed. Never one that a note still needs
    /// or that is in the player.
    func tidy() {
        guard !listOutOfReach else { return }
        guard Engine.plays else { return }
        let waiting = Set(store.data.liveNotes.filter { $0.state == .waitingForSound || $0.state == .makingWords }.map(\.episodeID))
        for (id, e) in entries where e.here {
            guard !waiting.contains(id), isInUse?(id) != true, !store.data.queue.contains(id) else { continue }
            let showID = String(id.split(separator: "/", maxSplits: 1).first ?? "")
            let showGone = store.hasReadSharedFile && store.data.shows[showID]?.isRemoved == true
            let mark = store.data.episode(id)
            if showGone || (mark.map { AutoDownloads.isDone(played: $0.played, lastPlayedAt: $0.lastPlayedAt, now: Date()) } ?? false) { remove(id) }
        }
        slimNext()
    }

    /// A video podcast is only heard: its sound is taken out of the file and the picture goes, which takes far less room.
    /// One at a time; never the file in the player, nor one a waiting note is cut from.
    private func slimNext() {
        guard Engine.plays, !listOutOfReach, !isSlimming else { return }
        let waiting = Set(store.data.liveNotes.filter { $0.state == .waitingForSound || $0.state == .makingWords }.map(\.episodeID))
        func free(_ id: String) -> Bool { !waiting.contains(id) && isInUse?(id) != true }
        guard let (id, e) = entries.first(where: { id, e in e.here && e.slim != true && ["mp4", "m4v", "mov"].contains((e.file as NSString).pathExtension.lowercased()) && free(id) }) else { return }
        isSlimming = true
        let old = Downloads.folder.appendingPathComponent(e.file), name = Engine.fileKey(id) + "-sound.m4a", new = Downloads.folder.appendingPathComponent(name)
        Task {
            let done = await VideoSound.takeOut(old, into: new)
            self.isSlimming = false
            // Removed, fetched again or taken into the player meanwhile: the video stays as it is, for another time.
            guard self.entries[id]?.file == e.file, self.entries[id]?.here == true, free(id) else { try? FileManager.default.removeItem(at: new); return }
            self.entries[id]?.slim = true
            if done { self.entries[id]?.file = name }
            // Written down first: when the app ends right here, the list names a file that is there.
            self.save()
            if done { try? FileManager.default.removeItem(at: old) }
            self.measure()
            self.slimNext()
        }
    }

    // MARK: The background session

    private func start() {
        let courier = DownloadCourier()
        courier.progress = { [weak self] id, taskID, part in Task { @MainActor in self?.progress(id, taskID, part) } }
        courier.arrived = { [weak self] id, taskID, file in Task { @MainActor in self?.arrived(id, taskID, file) } }
        courier.failed = { [weak self] id, taskID, why, again in Task { @MainActor in self?.failed(id, taskID, why, startAgain: again) } }
        courier.allDone = { Task { @MainActor in Downloads.backgroundDone?(); Downloads.backgroundDone = nil } }
        let config = URLSessionConfiguration.background(withIdentifier: Downloads.sessionName)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.httpMaximumConnectionsPerHost = 3
        self.courier = courier
        session = URLSession(configuration: config, delegate: courier, delegateQueue: nil)
        takeUpTasks()
    }
    /// What was loading when the app closed is still loading: take the tasks up again.
    private func takeUpTasks() {
        session?.getAllTasks { [weak self] all in
            let running = all.compactMap { $0 as? URLSessionDownloadTask }.filter { $0.state == .running || $0.state == .suspended }
            Task { @MainActor in self?.adopt(running) }
        }
    }

    private func adopt(_ running: [URLSessionDownloadTask]) {
        // Without the list nothing is known: no task is stopped and no file is tidied away until it is read.
        guard !listOutOfReach else { return }
        for t in running where !tasks.values.contains(where: { $0 === t }) {
            guard let id = t.taskDescription, entries[id] != nil, states[id] != .here, tasks[id] == nil else { t.cancel(); continue }
            tasks[id] = t
            let total = t.countOfBytesExpectedToReceive
            states[id] = .loading(total > 0 ? min(1, Double(t.countOfBytesReceived) / Double(total)) : 0)
            if t.state == .suspended { t.resume() }
        }
        // Written down as loading, but no task any more (the app was swiped away): start it again from what is there.
        for (id, e) in entries where !e.here && e.failed == nil && tasks[id] == nil { fetch(id: id, audio: e.audio, auto: e.auto, small: e.small ?? false) }
        tidy()
    }

    /// Only the task that is this episode's own now may say something about it (an older one was replaced).
    private func isCurrent(_ id: String, _ taskID: Int) -> Bool {
        guard entries[id] != nil, states[id] != .here else { return false }
        return tasks[id].map { $0.taskIdentifier == taskID } ?? true
    }

    private func progress(_ id: String, _ taskID: Int, _ part: Double) {
        guard isCurrent(id, taskID), tasks[id] != nil else { return }
        states[id] = .loading(part)
    }
    private func arrived(_ id: String, _ taskID: Int, _ file: String) {
        // A whole file for an episode that is wanted counts, whichever fetch brought it; a newer fetch of the
        // same episode is not needed any more.
        guard var e = entries[id], states[id] != .here || localFile(for: id) == nil else {
            // Nobody wants it any more (removed while loading).
            if entries[id] == nil { try? FileManager.default.removeItem(at: Downloads.folder.appendingPathComponent(file)) }
            return
        }
        if let newer = tasks[id], newer.taskIdentifier != taskID { newer.cancel() }
        try? FileManager.default.removeItem(at: Downloads.resumeFile(id))
        tasks[id] = nil
        e.file = file; e.here = true; e.failed = nil; e.slim = nil
        SoundReader.forget(id)
        entries[id] = e
        states[id] = .here
        changed()
        slimNext()
    }
    private func failed(_ id: String, _ taskID: Int, _ why: String, startAgain: Bool) {
        guard isCurrent(id, taskID), var e = entries[id] else { return }
        tasks[id] = nil
        if startAgain { fetch(id: id, audio: e.audio, auto: e.auto, small: e.small ?? false); return }
        e.failed = why
        entries[id] = e
        states[id] = .failed(why)
        changed()
    }

    private func changed() {
        save(); measure()
        for l in listeners { l() }
    }
    private func save() { if !listOutOfReach { LocalFile.write(entries, to: indexURL) } }
    private func measure() {
        Task.detached(priority: .utility) { [weak self] in
            let keys: [URLResourceKey] = [.fileSizeKey]
            let files = (try? FileManager.default.contentsOfDirectory(at: Downloads.folder, includingPropertiesForKeys: keys)) ?? []
            let sum = files.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: Set(keys)))?.fileSize ?? 0) }
            await MainActor.run { if let self, self.bytesUsed != sum { self.bytesUsed = sum } }
        }
    }

    // MARK: Names

    nonisolated static func resumeFile(_ id: String) -> URL { resumeFolder.appendingPathComponent(Engine.fileKey(id) + ".resume") }
    /// The file's name on this device: made from the episode's id, with an ending the player knows.
    nonisolated static func fileName(_ id: String, address: URL?, kind: String?) -> String {
        let known = ["mp3", "m4a", "mp4", "m4b", "aac", "wav", "ogg", "opus", "flac", "m4v", "mov"]
        var ext = address?.pathExtension.lowercased() ?? ""
        if !known.contains(ext) {
            let k = (kind ?? "").lowercased()
            ext = k.hasPrefix("video") ? (k.contains("quicktime") ? "mov" : "mp4") : k.contains("mp4") || k.contains("m4a") || k.contains("aac") ? "m4a" : k.contains("wav") ? "wav" : k.contains("ogg") ? "ogg" : "mp3"
        }
        return Engine.fileKey(id) + "." + ext
    }
}

/// Takes what the background session says (on its own thread) and passes it on.
private final class DownloadCourier: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    var progress: (@Sendable (String, Int, Double) -> Void)?
    var arrived: (@Sendable (String, Int, String) -> Void)?
    /// id, task, plain words, start again at once.
    var failed: (@Sendable (String, Int, String, Bool) -> Void)?
    var allDone: (@Sendable () -> Void)?
    private let lock = NSLock()
    private var said: [Int: Double] = [:]
    private var settled = Set<Int>()

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription, totalBytesExpectedToWrite > 0 else { return }
        let part = min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        lock.lock()
        let last = said[downloadTask.taskIdentifier] ?? -1
        let tell = part - last >= 0.02
        if tell { said[downloadTask.taskIdentifier] = part }
        lock.unlock()
        if tell { progress?(id, downloadTask.taskIdentifier, part) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        let taskID = downloadTask.taskIdentifier
        lock.lock(); settled.insert(taskID); lock.unlock()
        let http = downloadTask.response as? HTTPURLResponse
        if let code = http?.statusCode, !(200..<300).contains(code) {
            failed?(id, taskID, code == 404 || code == 410 ? NoteWords.episodeGone : "This episode could not be loaded.", false)
            return
        }
        // An error page or a few bytes instead of the episode.
        let size = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.intValue ?? 0
        guard DownloadCheck.isSound(kind: http?.mimeType, bytes: size) else {
            failed?(id, taskID, NoteWords.noSoundFile, false)
            return
        }
        // The file must be moved before this returns: iOS removes it right after.
        let name = Downloads.fileName(id, address: downloadTask.originalRequest?.url, kind: http?.mimeType)
        let dest = Downloads.folder.appendingPathComponent(name)
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.moveItem(at: location, to: dest)
            arrived?(id, taskID, name)
        } catch {
            failed?(id, taskID, NoteWords.storageFull, false)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let taskID = task.taskIdentifier
        lock.lock(); let done = settled.remove(taskID) != nil; said[taskID] = nil; lock.unlock()
        guard let id = task.taskDescription, let error = error as NSError?, !done else { return }
        // What was loaded so far is kept, so that the next try carries on from there.
        if let data = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { try? data.write(to: Downloads.resumeFile(id), options: .atomic) }
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled {
            // Stopped by iOS because the app was swiped away or its background time was taken: start again.
            // Stopped by the app itself (removed, or taken over by a tap): nothing to say.
            if error.userInfo[NSURLErrorBackgroundTaskCancelledReasonKey] != nil { failed?(id, taskID, "", true) }
            return
        }
        failed?(id, taskID, Engine.isNoInternet(error) ? "No internet" : "This episode could not be loaded.", false)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) { allDone?() }
}
