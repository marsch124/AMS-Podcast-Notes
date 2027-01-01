import SwiftUI
import Observation
import PodcastCore

@main
struct PodcastNotesApp: App {
    @State private var parts = AppParts()
    #if os(iOS)
    // ENGINE: tells iOS when episodes that finished loading in the background are taken in.
    @UIApplicationDelegateAdaptor(EngineAppDelegate.self) private var engineDelegate
    #endif

    #if os(iOS)
    @Environment(\.scenePhase) private var phase
    #endif
    var body: some Scene {
        #if os(macOS)
        Window("AMS Podcast Notes", id: "main") { root.frame(minWidth: 760, minHeight: 520) }
            .defaultSize(width: 1040, height: 720)
            .commands { AppCommands() }
        Settings { SettingsScreen().appParts(parts).testLook().frame(width: 540, height: 620) }
        Window("How it works", id: "guide") { NavigationStack { GuideView() }.testLook() }.defaultSize(width: 520, height: 700)
        Window("What's new", id: "news") { NavigationStack { WhatsNewView() }.testLook() }.defaultSize(width: 520, height: 700)
        #else
        WindowGroup { root }
            .backgroundTask(.appRefresh(Notices.task)) {
                // Planned first: should iOS stop the app on the way, there is a next time.
                await parts.notices.plan(); await parts.feeds.readTold(); await parts.notices.sent()
            }
            .onChange(of: phase) { _, now in if now == .background { parts.notices.plan() } else if now == .active { parts.notices.askIfNeeded(); parts.noteMaker.kick() } }
        #endif
    }
    private var root: some View { RootView().appParts(parts).testLook() }
}

/// Everything that exists once in the app, made in the right order at the start. Views get each part from the
/// environment: `@Environment(Store.self) private var store`, `@Environment(Player.self) private var player`, …
@MainActor
final class AppParts {
    let store: Store
    let desk: Desk
    let feeds: Feeds
    let downloads: Downloads
    let noteMaker: NoteMaker
    let clips: Clips
    let player: Player
    let facts: EpisodeFacts
    let out: SendOut
    #if os(iOS)
    let notices: Notices
    #endif

    init() {
        store = Store()
        Palette.shared.take(store.data.settings)
        desk = Desk()
        // ENGINE: the feeds fetch new episodes, the note maker waits for episodes, a sound bit pauses the podcast.
        downloads = Downloads(store: store)
        feeds = Feeds(store: store, downloads: downloads)
        noteMaker = NoteMaker(store: store, downloads: downloads)
        clips = Clips(store: store)
        let feeds = self.feeds
        noteMaker.transcript = { feeds.episode($0)?.transcript }
        player = Player(store: store, downloads: downloads, noteMaker: noteMaker, clips: clips)
        facts = EpisodeFacts(feeds: feeds, downloads: downloads)
        let maker = noteMaker
        out = SendOut(store: store) { maker.hasOpenComment($0) }
        let out = self.out
        maker.onPressed = { out.pressed($0) }
        store.onPutBack = { maker.kick() }
        #if os(iOS)
        notices = Notices(store: store, desk: desk)
        let notices = self.notices
        feeds.onRead = { notices.look(show: $0, episodes: $1) }
        #endif
        // The Lock Screen button, Siri and the Action button come in through here (Shared/KeepIntent.swift).
        let player = self.player
        KeepDoor.keep = { player.keep(from: .intent); return player.lastKeepMessage ?? "" }
    }
}
extension View {
    func appParts(_ p: AppParts) -> some View {
        environment(p.store).environment(p.desk).environment(p.feeds).environment(p.downloads).environment(p.noteMaker).environment(p.clips).environment(p.player).environment(p.facts).environment(p.out)
    }
}

/// The parts of the app: the tabs of iPhone and iPad. The player and Settings open on top. The Mac shows Notes only.
enum Part: String, CaseIterable, Identifiable, Hashable {
    case notes, shows, queue, search
    var id: String { "tab-" + rawValue }
    var title: String {
        switch self { case .notes: "Notes"; case .shows: "Shows"; case .queue: "Queue"; case .search: "Search" }
    }
    var symbol: String {
        switch self { case .notes: "note.text"; case .shows: "square.stack"; case .queue: "list.bullet"; case .search: "magnifyingglass" }
    }
    var colour: Color {
        switch self { case .notes, .search: Theme.notes; case .shows, .queue: Theme.shows }
    }
}

/// What he is writing on which note.
struct NoteWriting: Identifiable, Equatable {
    enum What: String, CaseIterable { case own, title, words }
    let noteID: String, what: What
    init(id: String, what: What) { noteID = id; self.what = what }
    var id: String { what == .own ? noteID : noteID + "-" + what.rawValue }
}

/// Where he is in the app. Launch arguments for pictures: `-open notes` (a part), `-note <id>` (a note).
@MainActor @Observable
final class Desk {
    var part: Part
    /// The note to show (from a link `amspodcastnotes://note/<id>`, or a tap). The Notes page opens it and sets it back to nil.
    var openNoteID: String?
    /// Which notes the Notes page lists: all, one show's, the archive or the bin.
    var notesPlace = NotesPlace.all
    /// Settings as a page on top (the gear on iPhone and iPad; the Mac has its own Settings window).
    var showsSettings = false
    /// The player as a page on top (iPhone and iPad).
    var showsPlayer = false
    /// The note he is writing on (his own words, its title, a corrected word). The page hangs on the main window, so neither a new note in the list
    /// nor a change of the window's width can close it with his words in it.
    var writing: NoteWriting?

    init() {
        let wanted = LaunchArg.value("-open") ?? ""
        part = Part(rawValue: wanted) ?? .notes
        showsPlayer = wanted == "listen"
        showsSettings = wanted == "settings"
        openNoteID = LaunchArg.value("-note")
        if openNoteID != nil { part = .notes }
        if Store.isSample {
            switch LaunchArg.value("-place") { case "archive": notesPlace = .archive; case "bin": notesPlace = .bin; case "show": notesPlace = .show(Sample.morning.id); default: break }
        }
    }
    /// A show to open on the Shows page; it opens as soon as the data has it.
    var openShowID: String?
    func openShow(_ id: String) { showsSettings = false; showsPlayer = false; openShowID = id; part = .shows }
    /// The notes of one show.
    func openNotes(ofShow id: String) { notesPlace = .show(id); part = .notes }
    /// A link into the app.
    func open(_ url: URL) {
        guard let id = Paragon.noteID(fromLink: url.absoluteString) else { return }
        showsSettings = false; showsPlayer = false
        part = .notes
        openNoteID = id
    }
}

private struct AppCommands: Commands {
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    var body: some Commands {
        #if os(macOS)
        CommandGroup(replacing: .help) {
            Button("How it works") { openWindow(id: "guide") }
            Button("What's new") { openWindow(id: "news") }
        }
        CommandGroup(replacing: .newItem) {}
        #endif
    }
}

/// iPhone and iPad: Apple's tab bar with the small player above it. Mac: the notes, with the open note beside them.
struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(\.scenePhase) private var phase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    /// Above the tab bar and the small player (on the iPad the tabs are at the top).
    private var undoLift: CGFloat { width == .compact ? 124 : 72 }
    #else
    @Environment(\.openSettings) private var openSettings
    private let undoLift: CGFloat = 14
    #endif

    var body: some View {
        parts
            .notSavedAlert(onSheet: false)
            .overlay(alignment: .bottom) { UndoBar().padding(.bottom, undoLift) }
            .background { Color.clear.sheet(item: Bindable(desk).writing) { w in NoteEditor(w, note: store.data.note(w.noteID)).notSavedAlert().testLook() } }
            .onOpenURL { desk.open($0) }
            .onAppear { store.firstScreenShown() }
            #if os(macOS)
            // `-open:settings`: the Settings window for a picture.
            .onAppear { if Store.isSample, desk.showsSettings { openSettings() } }
            // Quitting the Mac app changes no phase: the last letters are written here.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.flush() }
            #endif
            .onChange(of: phase) { _, new in
                if new == .active { store.cameToFront() } else { store.flush(); if new == .background { store.wentToBack() } }
            }
            .modifier(FollowsLook())
            .screenID("root")
    }

    #if os(iOS)
    private var parts: some View {
        @Bindable var desk = desk
        return TabView(selection: $desk.part) {
            Tab(Part.notes.title, systemImage: Part.notes.symbol, value: Part.notes) { NotesScreen() }
            Tab(Part.shows.title, systemImage: Part.shows.symbol, value: Part.shows) { ShowsScreen() }
            Tab(Part.queue.title, systemImage: Part.queue.symbol, value: Part.queue) { QueueScreen() }
            Tab(value: Part.search, role: .search) { SearchScreen() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { SmallPlayer() }
        .tint(desk.part.colour)
        .sheet(isPresented: $desk.showsPlayer) { PlayerSheet().notSavedAlert().testLook() }
        // On the tabs' own frame, so the player and Settings never wait for each other on one view.
        .background { Color.clear.sheet(isPresented: $desk.showsSettings) { SettingsScreen(isSheet: true).notSavedAlert().testLook() } }
    }
    #else
    private var parts: some View { NotesScreen().tint(Theme.notes) }
    #endif
}

#if os(iOS)
/// The gear: Settings, on Notes and Shows.
struct SettingsButton: ToolbarContent {
    @Environment(Desk.self) private var desk
    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button { desk.showsSettings = true } label: { Label("Settings", systemImage: "gearshape") }.accessibilityIdentifier("open-settings")
        }
    }
}
#endif

/// One plain line when something about saving or iCloud needs saying; nothing when all is well. Every main page
/// shows it at its top, so it is never silent.
struct StorageBanner: View {
    @Environment(Store.self) private var store
    var body: some View {
        if let line = store.localProblem ?? store.saveProblem.map({ "The last save did not work: \($0)" }) {
            Notice(symbol: "exclamationmark.triangle.fill", colour: Theme.alarm, title: "Not saved", text: line, id: "storage-alarm")
        } else if let line = store.storageNotice {
            Notice(symbol: "icloud.fill", colour: Theme.settings, title: "iCloud", text: line, id: "storage-notice") {
                if store.isCloudOff { CloudSettingsButton() }
            }
        }
    }
}

/// The same notice in a list: a part of its own, so it never sticks to the card below; without a notice there is no gap.
struct StorageRow: View {
    @Environment(Store.self) private var store
    var body: some View {
        if store.localProblem != nil || store.saveProblem != nil || store.storageNotice != nil {
            Section { StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
        }
    }
}

/// Opens the place where iCloud Drive is switched on.
struct CloudSettingsButton: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button {
            #if os(iOS)
            if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
            #else
            if let u = URL(string: "x-apple.systempreferences:com.apple.preferences.AppleIDPrefPane") { openURL(u) }
            #endif
        } label: { Label("Open Settings", systemImage: "gear") }
            .buttonStyle(SoftButton(colour: Theme.settings)).fixedSize().accessibilityIdentifier("cloud-settings")
    }
}

/// "Removed …" with Undo, at the foot, for ten seconds.
struct UndoBar: View {
    @Environment(Store.self) private var store
    var body: some View {
        if let u = store.undo {
            HStack(spacing: 10) {
                Text(u.text).font(.subheadline).lineLimit(2)
                if !u.isNote { Button { store.takeBack() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.settings)).fixedSize().accessibilityIdentifier("undo") }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Theme.card, in: Capsule()).overlay { Capsule().stroke(.quaternary) }.shadow(color: .black.opacity(0.18), radius: 8, y: 2)
            .padding(.horizontal, 12).transition(.move(edge: .bottom).combined(with: .opacity)).accessibilityElement(children: .contain).accessibilityIdentifier("undo-bar")
        }
    }
}

/// "Not saved": a change that could not be kept. On the main window and on every page that opens on top, because
/// an alert on what lies behind never shows. The page opened last says it.
private struct NotSavedAlert: ViewModifier {
    let onSheet: Bool
    @Environment(Store.self) private var store
    @State private var level = 0
    func body(content: Content) -> some View {
        content.alert("Not saved", isPresented: Binding(get: { store.notSaved != nil && store.sheetsOpen == level },
                                                         set: { if !$0 { store.notSaved = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.notSaved ?? "") }
        .onAppear { if onSheet, level == 0 { store.sheetsOpen += 1; level = store.sheetsOpen } }
        .onDisappear { if onSheet, level > 0 { store.sheetsOpen = level - 1; level = 0 } }
    }
}
extension View {
    /// On every page with Save that opens on top (`onSheet: true`, the default).
    func notSavedAlert(onSheet: Bool = true) -> some View { modifier(NotSavedAlert(onSheet: onSheet)) }
}
