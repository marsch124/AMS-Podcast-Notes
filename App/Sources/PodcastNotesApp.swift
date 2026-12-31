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

    var body: some Scene {
        #if os(macOS)
        Window("AMS Podcast Notes", id: "main") { root.frame(minWidth: 760, minHeight: 520) }
            .defaultSize(width: 1040, height: 720)
            .commands { AppCommands(desk: parts.desk) }
        Window("How it works", id: "guide") { NavigationStack { GuideView() }.testLook() }.defaultSize(width: 520, height: 700)
        Window("What's new", id: "news") { NavigationStack { WhatsNewView() }.testLook() }.defaultSize(width: 520, height: 700)
        #else
        WindowGroup { root }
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

    init() {
        store = Store()
        desk = Desk()
        // ENGINE: the feeds fetch new episodes, the note maker waits for episodes, a sound bit pauses the podcast.
        downloads = Downloads(store: store)
        feeds = Feeds(store: store, downloads: downloads)
        noteMaker = NoteMaker(store: store, downloads: downloads)
        clips = Clips(store: store)
        player = Player(store: store, downloads: downloads, noteMaker: noteMaker, clips: clips)
        // The Lock Screen button, Siri and the Action button come in through here (Shared/KeepIntent.swift).
        let player = self.player
        KeepDoor.keep = { player.keep(from: .intent); return player.lastKeepMessage ?? "" }
    }
}
extension View {
    func appParts(_ p: AppParts) -> some View {
        environment(p.store).environment(p.desk).environment(p.feeds).environment(p.downloads).environment(p.noteMaker).environment(p.clips).environment(p.player)
    }
}

/// The parts of the app: the four tabs of the iPhone, and Settings.
enum Part: String, CaseIterable, Identifiable, Hashable {
    case listen, notes, shows, queue, settings
    /// Also its identifier on the screen: "tab-listen", "tab-notes", "tab-shows", "tab-queue", "tab-settings".
    var id: String { "tab-" + rawValue }
    var title: String {
        switch self { case .listen: "Listen"; case .notes: "Notes"; case .shows: "Shows"; case .queue: "Queue"; case .settings: "Settings" }
    }
    var symbol: String {
        switch self { case .listen: "play.circle"; case .notes: "note.text"; case .shows: "square.grid.2x2"; case .queue: "list.bullet"; case .settings: "gearshape" }
    }
    var colour: Color {
        switch self { case .listen: Theme.listen; case .notes: Theme.notes; case .shows, .queue: Theme.shows; case .settings: Theme.settings }
    }
    /// The iPhone's tabs. Settings opens from the gear on Shows.
    static let tabs: [Part] = [.listen, .notes, .shows, .queue]
    /// The side bar of iPad and Mac. The Mac reads and searches notes in 0.1; listening is on the iPhone.
    static var sidebar: [Part] {
        #if os(macOS)
        [.notes, .settings]
        #else
        [.listen, .notes, .shows, .queue, .settings]
        #endif
    }
}

/// Where he is in the app. Launch arguments for pictures: `-open notes` (a part), `-note <id>` (a note).
@MainActor @Observable
final class Desk {
    var part: Part
    /// The note to show (from a link `amspodcastnotes://note/<id>`, or a tap). The Notes page opens it and sets it back to nil.
    var openNoteID: String?
    /// Settings as a page on top (the iPhone's gear).
    var showsSettings = false
    /// The player as a page on top (iPhone).
    var showsPlayer = false
    var tab = "notes"

    init() {
        let wanted = LaunchArg.value("-open").flatMap { Part(rawValue: $0) }
        part = wanted.flatMap { Part.sidebar.contains($0) ? $0 : nil } ?? Part.sidebar[0]
        openNoteID = LaunchArg.value("-note")
        if openNoteID != nil { part = .notes }
    }
    /// A link into the app.
    func open(_ url: URL) {
        guard let id = Paragon.noteID(fromLink: url.absoluteString) else { return }
        showsSettings = false
        part = .notes
        openNoteID = id
    }
}

private struct AppCommands: Commands {
    var desk: Desk
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    var body: some Commands {
        #if os(macOS)
        CommandGroup(replacing: .help) {
            Button("How it works") { openWindow(id: "guide") }
            Button("What's new") { openWindow(id: "news") }
        }
        CommandGroup(replacing: .appSettings) { Button("Settings…") { desk.part = .settings }.keyboardShortcut(",") }
        CommandGroup(replacing: .newItem) {}
        #endif
        CommandGroup(before: .toolbar) { Button("Notes") { desk.part = .notes }.keyboardShortcut("1") }
    }
}

/// iPhone: four tabs. iPad and Mac: a side bar.
struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(\.scenePhase) private var phase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    #endif
    private var isNarrow: Bool {
        #if os(iOS)
        width == .compact
        #else
        false
        #endif
    }

    /// Above the tab bar, and above the small player when it is there.
    private var undoLift: CGFloat {
        #if os(iOS)
        let small: CGFloat = player.current != nil && desk.part != .listen && desk.part != .settings ? 52 : 0
        return (isNarrow ? 60 : 14) + small
        #else
        return 14
        #endif
    }

    var body: some View {
        @Bindable var desk = desk
        Group { if isNarrow { tabs } else { sidebar } }
            .tint(desk.part.colour)
            .notSavedAlert(onSheet: false)
            .overlay(alignment: .bottom) { UndoBar().padding(.bottom, undoLift) }
            .sheet(isPresented: $desk.showsSettings) { SettingsScreen(isSheet: true).notSavedAlert().testLook() }
            .onOpenURL { desk.open($0) }
            // A narrow window has no Settings tab: it opens as a page on top instead.
            .onChange(of: isNarrow, initial: true) { _, narrow in if narrow, desk.part == .settings { desk.part = .shows; desk.showsSettings = true } }
            .onAppear { store.firstScreenShown() }
            #if os(macOS)
            // Quitting the Mac app changes no phase: the last letters are written here.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.flush() }
            #endif
            .onChange(of: phase) { _, new in
                if new == .active { store.cameToFront() } else { store.flush(); if new == .background { store.wentToBack() } }
            }
            .screenID("root")
    }

    private var tabs: some View {
        #if os(iOS)
        @Bindable var desk = desk
        return TabView(selection: $desk.tab) {
            Tab("Notes", systemImage: "note.text", value: "notes") { NotesScreen() }
            Tab("Shows", systemImage: "square.stack", value: "shows") { ShowsScreen() }
            Tab("Queue", systemImage: "list.bullet", value: "queue") { QueueScreen() }
            Tab(value: "search", role: .search) { SearchScreen() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { SmallPlayer() }
        .sheet(isPresented: $desk.showsPlayer) { PlayerSheet().testLook() }
        // The parts of the app still say "open Listen": on the iPhone that is the player on top.
        .onChange(of: desk.part, initial: true) { _, p in
            if p == .listen { if LaunchArg.value("-open") == "listen" || desk.showsPlayer { desk.showsPlayer = true }; desk.part = .notes } else if p != .settings { desk.tab = p.rawValue }
        }
        #else
        return EmptyView()
        #endif
    }

    private var sidebar: some View {
        @Bindable var desk = desk
        return NavigationSplitView {
            List(selection: Binding(get: { Optional(desk.part) }, set: { if let p = $0 { desk.part = p } })) {
                ForEach(Part.sidebar) { p in
                    Label(p.title, systemImage: p.symbol).tag(p).accessibilityIdentifier(p.id)
                }
            }
            .navigationTitle("Podcast Notes")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .safeAreaInset(edge: .bottom) {
                Label("Listening is on the iPhone", systemImage: "iphone").font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.bottom, 8)
                    .accessibilityIdentifier("mac-listening-line")
            }
            #endif
        } detail: { page(desk.part) }
    }

    @ViewBuilder private func page(_ p: Part) -> some View {
        switch p {
        case .listen: ListenScreen()
        case .notes: NotesScreen()
        case .shows: ShowsScreen()
        case .queue: QueueScreen()
        case .settings: SettingsScreen()
        }
    }
}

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
