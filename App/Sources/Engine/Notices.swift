#if os(iOS)
import Foundation
import BackgroundTasks
import PodcastCore
import UIKit
import UserNotifications

/// "A new episode of …": a message on the iPhone for the shows he chose. iOS lets the app look now and then in the
/// background; when, iOS decides. Only the iPhone says it, so that an iPad does not say it a second time.
@MainActor
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    nonisolated static let task = "com.schabbauer.AMSPodcastNotes.refresh"
    private nonisolated static let toldKey = "toldEpisodes"
    /// Everything that waits for the message service of iOS waits here, never on the screen's thread.
    private nonisolated static let queue = DispatchQueue(label: "podcastnotes.notices", qos: .utility)
    private let store: Store
    private let desk: Desk
    private static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    init(store: Store, desk: Desk) {
        self.store = store; self.desk = desk
        super.init()
        guard !Engine.isQuiet else { return }
        // Before the app has finished starting, so that a tap with the app closed arrives.
        UNUserNotificationCenter.current().delegate = self
    }

    /// He switched it on for a show: from now on.
    static func begin(showID: String, list: [FeedEpisode]) {
        guard !Engine.isQuiet, isPhone else { return }
        // No list yet: the first read of the feed says what is there already.
        set(list.isEmpty ? nil : Told(began: Date(), list: list), showID)
        ask()
    }
    /// Asks iOS once whether messages are allowed.
    static func ask() { queue.async { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } } }
    /// Switched on on the iPad, or a new iPhone: this iPhone has not asked yet.
    func askIfNeeded() {
        guard !Engine.isQuiet, Notices.isPhone, store.data.liveShows.contains(where: \.tells) else { return }
        Task { if await Notices.status() == .notDetermined, Engine.isInFront { Notices.ask() } }
    }
    private static func status() async -> UNAuthorizationStatus {
        await withCheckedContinuation { c in queue.async { UNUserNotificationCenter.current().getNotificationSettings { s in c.resume(returning: s.authorizationStatus) } } }
    }
    static func notAsked() async -> Bool { Engine.isQuiet || !isPhone ? false : await status() == .notDetermined }
    /// nil = allowed, or not asked yet; else why nothing will come.
    static func problem() async -> String? {
        if Engine.isQuiet { return nil }
        if !isPhone { return "The message comes on your iPhone." }
        return await status() == .denied ? "Messages of this app are switched off in the iPhone’s Settings." : nil
    }
    private static func told(_ id: String) -> Told? { (UserDefaults.standard.dictionary(forKey: toldKey)?[id] as? Data).flatMap { try? JSONDecoder().decode(Told.self, from: $0) } }
    private static func set(_ t: Told?, _ id: String) {
        var all = UserDefaults.standard.dictionary(forKey: toldKey) ?? [:]
        all[id] = t.flatMap { try? JSONEncoder().encode($0) }
        UserDefaults.standard.set(all, forKey: toldKey)
    }

    /// A feed was read: says what is new in it. With the app in front nothing is said, he sees it.
    func look(show: Show, episodes: [FeedEpisode]) {
        guard !Engine.isQuiet, Notices.isPhone else { return }
        // Switched off: the next time it is on starts afresh, on whichever device he does it.
        guard show.tells else { if Notices.told(show.id) != nil { Notices.set(nil, show.id) }; return }
        // Switched on on another device, or a new phone: from now on.
        guard var told = Notices.told(show.id) else { Notices.set(Told(began: Date(), list: episodes), show.id); return }
        let before = told, found = told.take(episodes, now: Date())
        if told != before { Notices.set(told, show.id) }
        let played = store.data.playedIDs(found, of: show), new = found.filter { !played.contains($0.id) }
        guard !new.isEmpty, UIApplication.shared.applicationState != .active else { return }
        for e in new {
            let c = UNMutableNotificationContent()
            c.title = show.title; c.body = e.title; c.sound = .default; c.threadIdentifier = show.id; c.userInfo = ["show": show.id]
            let r = UNNotificationRequest(identifier: "episode-" + e.id, content: c, trigger: nil)
            let before = sending
            sending = Task.detached { await before?.value; try? await UNUserNotificationCenter.current().add(r) }
        }
    }

    private var sending: Task<Void, Never>?
    /// Every message is in the hands of iOS: only then may the app be put to sleep again.
    func sent() async { await sending?.value }

    /// Asked of iOS each time the app leaves the front; only while a show is chosen.
    func plan() {
        guard !Engine.isQuiet, Notices.isPhone else { return }
        guard store.data.liveShows.contains(where: \.tells) else { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Notices.task); return }
        let r = BGAppRefreshTaskRequest(identifier: Notices.task)
        r.earliestBeginDate = Date().addingTimeInterval(3600)
        try? BGTaskScheduler.shared.submit(r)
    }

    // The forms with a handler, answered on the main thread: the others end the app when a message is tapped.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let show = response.notification.request.content.userInfo["show"] as? String
        DispatchQueue.main.async {
            if let show { MainActor.assumeIsolated { self.desk.openShow(show) } }
            done()
        }
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async { done([]) }
    }
}
#endif
