import AppIntents
#if os(iOS)
import UIKit
#endif

/// What he can say to Siri without setting anything up, and what Shortcuts and the Action button offer.
/// (Only in the app, not in the Controls extension.)
struct PodcastNotesShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: KeepNoteIntent(),
                    phrases: ["Keep that in \(.applicationName)", "Keep the last half minute in \(.applicationName)"],
                    shortTitle: "Keep", systemImageName: "bookmark.fill")
    }
}

#if os(iOS)
/// The one thing the engine needs from iOS at the app's start: when iOS wakes the app because episodes finished
/// loading while it was closed, it wants to be told when they are taken in.
final class EngineAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        Downloads.backgroundDone = completionHandler
    }
}
#endif
