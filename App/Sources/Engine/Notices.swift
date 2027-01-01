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
    private nonisolated static let sinceKey = "toldUntil"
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

    /// He switched it on for a show: from now on. Asks iOS once whether messages are allowed.
    static func begin(showID: String) {
        guard !Engine.isQuiet else { return }
        setSince(showID, Date())
        queue.async { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    }
    /// nil = allowed, or not asked yet; else why nothing will come.
    static func problem() async -> String? {
        if Engine.isQuiet { return nil }
        if !isPhone { return "The message comes on your iPhone." }
        let s = await withCheckedContinuation { c in queue.async { UNUserNotificationCenter.current().getNotificationSettings { s in c.resume(returning: s.authorizationStatus) } } }
        return s == .denied ? "Messages of this app are switched off in the iPhone’s Settings." : nil
    }
    private static func since(_ id: String) -> Date? { (UserDefaults.standard.dictionary(forKey: sinceKey)?[id] as? Double).map(Date.init(timeIntervalSince1970:)) }
    private static func setSince(_ id: String, _ d: Date) {
        var all = UserDefaults.standard.dictionary(forKey: sinceKey) ?? [:]
        all[id] = d.timeIntervalSince1970
        UserDefaults.standard.set(all, forKey: sinceKey)
    }

    /// A feed was read: says what is new in it. With the app in front nothing is said, he sees it.
    func look(show: Show, episodes: [FeedEpisode]) {
        guard !Engine.isQuiet, Notices.isPhone, show.tells else { return }
        // Switched on on another device, or a new phone: from now on.
        guard let since = Notices.since(show.id) else { Notices.setSince(show.id, Date()); return }
        let new = NewEpisodes.toTell(episodes.filter { !store.data.isPlayed($0) }, since: since, now: Date())
        guard let newest = new.first?.date else { return }
        Notices.setSince(show.id, newest)
        guard UIApplication.shared.applicationState != .active else { return }
        for e in new {
            let c = UNMutableNotificationContent()
            c.title = show.title; c.body = e.title; c.sound = .default; c.threadIdentifier = show.id; c.userInfo = ["show": show.id]
            let r = UNNotificationRequest(identifier: "episode-" + e.id, content: c, trigger: nil)
            Notices.queue.async { UNUserNotificationCenter.current().add(r) }
        }
    }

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
