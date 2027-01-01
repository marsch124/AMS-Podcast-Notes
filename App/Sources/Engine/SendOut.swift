import SwiftUI
import Observation
import PodcastCore
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
import MessageUI
#else
import AppKit
#endif

/// What goes out of the app without a tap, and the folders other apps read: every note to PARAGON, a file a show for
/// Obsidian, everything as plain files. Nothing here changes a note, except the mark that it was sent.
@MainActor @Observable
final class SendOut {
    private let store: Store
    /// His spoken comment to a note is still to become words: the note waits for it.
    @ObservationIgnored private let commentOpen: (String) -> Bool
    /// Why sending by itself stands still, in plain words.
    private(set) var paragonProblem: String?
    private(set) var obsidianName: String?
    private(set) var obsidianLine: String?
    /// While everything is being handed over.
    private(set) var handing = false
    private(set) var handedLine: String?

    private nonisolated static let handedKey = "paragonHandedOver", folderKey = "obsidianFolder"
    private nonisolated static var hereURL: URL { Engine.folder("Notes").appendingPathComponent("to send from here.json") }
    /// Not written yet: after a restart, before the iPhone is unlocked, the list cannot be read, and is never written over.
    @ObservationIgnored private var pressedNow: [String] = []
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var writing = false
    /// One after the other, off the screen's thread: a folder in iCloud or on a network can be slow.
    @ObservationIgnored private let io = DispatchQueue(label: "podcastnotes.sendout", qos: .utility)

    init(store: Store, commentOpen: @escaping (String) -> Bool) {
        self.store = store; self.commentOpen = commentOpen
        if Store.isSample { obsidianName = LaunchArg.has("-obsidian") ? "Podcasts" : nil; return }
        guard !Engine.isQuiet else { return }
        if let (url, _) = SendOut.obsidianFolder() { obsidianName = url.lastPathComponent }
        watch(); soon()
    }

    /// A note was pressed on this iPhone: only it sends the note, so two devices never send the same one. Kept until the
    /// note has gone, also over a restart.
    func pressed(_ id: String) {
        guard !Engine.isQuiet else { return }
        pressedNow.append(id)
        _ = here()
    }
    /// The notes pressed here; nil while the list is out of reach.
    private func here() -> Set<String>? {
        var known: [String]
        switch LocalFile.look([String].self, SendOut.hereURL) {
        case .value(let v): known = v
        case .absent: known = []
        case .outOfReach: return nil
        }
        if !pressedNow.isEmpty { known = Array((known + pressedNow).suffix(2000)); LocalFile.write(known, to: SendOut.hereURL); pressedNow = [] }
        return Set(known)
    }

    /// Looks a few seconds after the last change of the notes.
    private func watch() {
        withObservationTracking { _ = store.data.notes; _ = store.data.settings.sendAllSince } onChange: { [weak self] in
            Task { @MainActor in self?.watch(); self?.soon() }
        }
    }
    private func soon(after seconds: Double = 4) {
        later?.cancel()
        later = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            let waits = self.sendDue()
            self.writeObsidian()
            if waits { self.soon(after: 60) }
        }
    }

    // MARK: Every note to PARAGON

    static func opens(_ scheme: String) -> Bool {
        guard let u = URL(string: scheme + "://") else { return false }
        #if os(macOS)
        return NSWorkspace.shared.urlForApplication(toOpen: u) != nil
        #else
        return UIApplication.shared.canOpenURL(u)
        #endif
    }
    private nonisolated static func group(_ name: String) -> URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) }

    /// True when something waits that nobody will announce.
    private func sendDue() -> Bool {
        #if os(iOS)
        let handed = Set(UserDefaults.standard.stringArray(forKey: SendOut.handedKey) ?? [])
        guard let here = here() else { return true }
        let due = Paragon.due(store.data).filter { here.contains($0.id) && !handed.contains($0.id) }
        guard store.data.settings.sendAllSince != nil else { paragonProblem = nil; return false }
        guard SendOut.opens("amspara"), let folder = SendOut.group("group.com.schabbauer.amspara") else { paragonProblem = "PARAGON is not on this iPhone. The notes wait here."; return !due.isEmpty }
        paragonProblem = nil
        var waits = false
        for n in due {
            if commentOpen(n.id) { waits = true; continue }
            guard let bytes = try? ParagonLine(n).bytes(), SendOut.append(bytes, to: folder.appendingPathComponent(ParagonLine.fileName)) else {
                paragonProblem = "A note could not be handed to PARAGON. It is tried again."
                return true
            }
            // Remembered here first: also when the mark cannot be saved, the note never goes twice.
            UserDefaults.standard.set(Array(((UserDefaults.standard.stringArray(forKey: SendOut.handedKey) ?? []) + [n.id]).suffix(2000)), forKey: SendOut.handedKey)
            store.fillNote(n.id) { $0.setSent() }
        }
        return waits
        #else
        return false
        #endif
    }

    /// One line at the end, in one write, the way PARAGON's own Share button does it. PARAGON may take the file away in the
    /// same moment: then the line goes into the new one. Lines of other apps are never touched.
    private nonisolated static func append(_ line: Data, to url: URL) -> Bool {
        var fd: Int32 = -1
        for _ in 0..<20 {
            fd = open(url.path, O_RDWR | O_APPEND | O_CREAT, 0o644)
            guard fd >= 0 else { return false }
            _ = flock(fd, LOCK_SH | LOCK_NB)
            var mine = stat(), there = stat()
            if fstat(fd, &mine) == 0, stat(url.path, &there) == 0, mine.st_ino == there.st_ino { break }
            close(fd); fd = -1
        }
        guard fd >= 0 else { return false }
        let h = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? h.close() }
        var bytes = Data()
        if let end = try? h.seekToEnd(), end > 0, (try? h.seek(toOffset: end - 1)) != nil, let last = try? h.read(upToCount: 1), last.first != 0x0A { bytes.append(0x0A) }
        bytes.append(line)
        return (try? h.write(contentsOf: bytes)) != nil
    }

    // MARK: A book to Reading Companion

    /// Adds the book to the list Reading Companion takes its wishes from when it opens. nil = done; else why not.
    func sendBook(title: String, author: String) -> String? {
        if Engine.isQuiet { return nil }
        #if os(iOS)
        guard SendOut.opens("amsreading"), let folder = SendOut.group("group.com.schabbauer.AMSReadingCompanion") else { return "Reading Companion is not on this device." }
        let url = folder.appendingPathComponent(BookTip.fileName)
        let old = FileManager.default.fileExists(atPath: url.path) ? (try? Data(contentsOf: url)) ?? Data("?".utf8) : nil
        guard let new = BookTip.adding(title: title, author: author, to: old), (try? new.write(to: url, options: .atomic)) != nil else { return "The book could not be handed over. Try again." }
        return nil
        #else
        return "Reading Companion takes books on the iPhone and iPad."
        #endif
    }

    // MARK: A file for each show (Obsidian)

    private nonisolated static func obsidianFolder() -> (URL, Bool)? {
        guard let mark = UserDefaults.standard.data(forKey: folderKey) else { return nil }
        var stale = false
        #if os(macOS)
        let url = try? URL(resolvingBookmarkData: mark, options: .withSecurityScope, bookmarkDataIsStale: &stale)
        #else
        let url = try? URL(resolvingBookmarkData: mark, bookmarkDataIsStale: &stale)
        #endif
        return url.map { ($0, stale) }
    }
    func choose(obsidian url: URL) {
        let open = url.startAccessingSecurityScopedResource(); defer { if open { url.stopAccessingSecurityScopedResource() } }
        #if os(macOS)
        let mark = try? url.bookmarkData(options: .withSecurityScope)
        #else
        let mark = try? url.bookmarkData()
        #endif
        guard let mark else { obsidianLine = "This folder cannot be used. Choose another."; return }
        UserDefaults.standard.set(mark, forKey: SendOut.folderKey)
        obsidianName = url.lastPathComponent; obsidianLine = nil; round += 1; written = nil
        writeObsidian()
    }
    /// The files stay where they are.
    func stopObsidian() { UserDefaults.standard.removeObject(forKey: SendOut.folderKey); obsidianName = nil; obsidianLine = nil; round += 1; written = nil }

    /// What the files say already: where he listens and what he queues changes nothing in them.
    @ObservationIgnored private var written: (notes: Records<Note>, shows: [String])?
    /// Another folder was chosen, or none, while one was being written.
    @ObservationIgnored private var round = 0
    private func writeObsidian() {
        guard !Engine.isQuiet, obsidianName != nil, store.hasReadSharedFile, !writing else { return }
        let data = store.data, titles = data.shows.items.map { $0.id + $0.title }, now = round
        if let written, written.notes == data.notes, written.shows == titles { return }
        writing = true
        io.async {
            let (result, whole) = SendOut.writeShows(data)
            Task { @MainActor in
                self.writing = false
                guard now == self.round else { self.writeObsidian(); return }
                self.written = whole ? (data.notes, titles) : nil
                self.obsidianLine = result
                if self.store.data.notes != data.notes { self.soon() }
            }
        }
    }
    /// Only files the app made itself, and only when they say something else than before.
    private nonisolated static func writeShows(_ data: Library) -> (String, Bool) {
        guard let (folder, stale) = obsidianFolder() else { return ("The folder is not there any more. Choose it again.", false) }
        let open = folder.startAccessingSecurityScopedResource(); defer { if open { folder.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.fileExists(atPath: folder.path) else { return ("The folder is not there right now.", false) }
        if stale {
            #if os(macOS)
            if let m = try? folder.bookmarkData(options: .withSecurityScope) { UserDefaults.standard.set(m, forKey: folderKey) }
            #else
            if let m = try? folder.bookmarkData() { UserDefaults.standard.set(m, forKey: folderKey) }
            #endif
        }
        var failed = 0, shows = 0, left = 0
        for (id, all) in Dictionary(grouping: data.notes.items, by: \.showID).sorted(by: { $0.key < $1.key }) {
            let live = all.filter { !$0.isRemoved }
            let title = data.show(id)?.title ?? live.first?.showTitle ?? all[0].showTitle
            var base = ShowFile.name(title); base.removeLast(3)
            var done = false
            // Another show, or a file of his own, may have the name already.
            for k in 1...9 where !done {
                let url = folder.appendingPathComponent(k == 1 ? base + ".md" : base + " \(k).md")
                switch read(url) {
                case .absent:
                    done = true
                    if !live.isEmpty, let t = ShowFile.text(showID: id, title: title, notes: live, old: nil), !write(t, url) { failed += 1 }
                case .text(let old):
                    guard ShowFile.belongs(old, to: id) else { continue }
                    done = true
                    if ShowFile.lostHeading(old) { left += 1; continue }
                    if let t = ShowFile.text(showID: id, title: title, notes: live, old: old), !write(t, url) { failed += 1 }
                case .outOfReach: done = true; failed += 1
                }
            }
            if !done { failed += 1 }
            if !live.isEmpty { shows += 1 }
        }
        if failed > 0 { return ("\(count(failed, "file")) could not be written. Tried again with the next note.", false) }
        if left > 0 { return ("The heading “My own lines” is missing in \(count(left, "file")), so nothing is written there. Put it back.", false) }
        return ("\(count(shows, "file")), up to date", true)
    }
    private enum Old { case absent, text(String), outOfReach }
    private nonisolated static func read(_ url: URL) -> Old {
        // A file still in iCloud must never be taken for one that is not there.
        let stand = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
        if FileManager.default.fileExists(atPath: stand.path) { try? FileManager.default.startDownloadingUbiquitousItem(at: url); return .outOfReach }
        guard FileManager.default.fileExists(atPath: url.path) else { return .absent }
        guard Copies.isOnDevice(url) else { try? FileManager.default.startDownloadingUbiquitousItem(at: url); return .outOfReach }
        var got: Old = .outOfReach, problem: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &problem) { u in
            if let d = try? Data(contentsOf: u), let t = String(data: d, encoding: .utf8) { got = .text(t) }
        }
        return got
    }
    private nonisolated static func write(_ text: String, _ url: URL) -> Bool {
        var ok = false, problem: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &problem) { u in ok = (try? Data(text.utf8).write(to: u, options: .atomic)) != nil }
        return ok
    }

    // MARK: Everything as plain files

    /// A new folder inside the one he chose; nothing that is there already is touched.
    func handOver(to place: URL) {
        guard !handing else { return }
        handing = true; handedLine = nil
        let data = store.data, clips = store.clipsFolder
        io.async {
            let line = SendOut.writeAll(data, clips: clips, to: place)
            Task { @MainActor in self.handing = false; self.handedLine = line }
        }
    }
    private nonisolated static func writeAll(_ data: Library, clips: URL?, to place: URL) -> String {
        let open = place.startAccessingSecurityScopedResource(); defer { if open { place.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default, name = PlainFolder.name(now: Date())
        var folder = place.appendingPathComponent(name, isDirectory: true), k = 2
        while fm.fileExists(atPath: folder.path) { folder = place.appendingPathComponent(name + " \(k)", isDirectory: true); k += 1 }
        let content = PlainFolder.content(data)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for f in content.files {
                let u = folder.appendingPathComponent(f.path)
                try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(f.text.utf8).write(to: u, options: .atomic)
            }
        } catch { return "It could not be written: \(error.localizedDescription)" }
        // Sounds still in iCloud are asked for all at once; each gets its time, two minutes in all.
        let sounds = content.sounds.compactMap { s in clips.map { (from: $0.appendingPathComponent(s.clip), to: folder.appendingPathComponent(s.path)) } }
        for s in sounds where !Copies.isOnDevice(s.from) { try? fm.startDownloadingUbiquitousItem(at: s.from) }
        let end = Date().addingTimeInterval(120)
        var missing = content.sounds.count - sounds.count
        for s in sounds {
            while !Copies.isOnDevice(s.from), Date() < end, fm.fileExists(atPath: s.from.path) || fm.fileExists(atPath: s.from.deletingLastPathComponent().appendingPathComponent("." + s.from.lastPathComponent + ".icloud").path) { Thread.sleep(forTimeInterval: 0.3) }
            try? fm.createDirectory(at: s.to.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !Copies.isOnDevice(s.from) || (try? fm.copyItem(at: s.from, to: s.to)) == nil { missing += 1 }
        }
        return "“\(folder.lastPathComponent)”: \(count(data.liveNotes.count, "note")), \(count(content.sounds.count - missing, "sound"))." + (missing > 0 ? " \(count(missing, "sound")) could not be fetched." : "")
    }
}

// MARK: - A message to Anna, Apple Notes

enum Messages {
    /// True when this device can write a message.
    static var canSend: Bool {
        #if os(iOS)
        MFMessageComposeViewController.canSendText()
        #else
        NSSharingService(named: .composeMessage) != nil
        #endif
    }
    #if os(macOS)
    @MainActor static func open(to address: String, text: String) -> Bool {
        guard let s = NSSharingService(named: .composeMessage), s.canPerform(withItems: [text]) else { return false }
        s.recipients = [address]; s.perform(withItems: [text])
        return true
    }
    #endif
}
#if os(macOS)
enum AppleNotes {
    @MainActor static func add(_ text: String) -> Bool {
        guard let s = NSSharingService(named: NSSharingService.Name("com.apple.Notes.SharingExtension")), s.canPerform(withItems: [text]) else { return false }
        s.perform(withItems: [text])
        return true
    }
}
#else
/// Apple's message page, with the text and the address filled in; he presses Send.
struct MessagePage: UIViewControllerRepresentable {
    var address: String, text: String
    var done: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let c = MFMessageComposeViewController()
        c.recipients = [address]; c.body = text; c.messageComposeDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: MFMessageComposeViewController, context: Context) {}
    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func messageComposeViewController(_ c: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) { done() }
    }
}
/// Apple's share page with the apps only (Notes among them), without the built-in actions.
struct AppsPage: UIViewControllerRepresentable {
    var text: String
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        c.excludedActivityTypes = [.airDrop, .message, .mail, .copyToPasteboard, .print, .addToReadingList, .assignToContact, .saveToCameraRoll, .postToFacebook, .postToTwitter]
        return c
    }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
#endif
