import SwiftUI
import PodcastCore

/// Settings: what a press keeps, the player, the room the downloads take, how to press, what the app can and
/// cannot do, iCloud and the safety copies, How it works, What's new, the version.
/// A change here counts at once (as in the iPhone's own Settings); on the iPhone the page closes with Done.
struct SettingsScreen: View {
    var isSheet = false
    @Environment(Store.self) private var store
    @Environment(Player.self) private var player
    @Environment(Feeds.self) private var feeds
    @Environment(Downloads.self) private var downloads
    @Environment(\.dismiss) private var dismiss
    enum Page: Hashable { case copies, guide, news, press, limits, names, practice, send, look, check }
    @State private var path: [Page] = {
        switch LaunchArg.value("-page") {
        case "copies": [.copies]; case "guide": [.guide]; case "news": [.news]; case "press": [.press]; case "limits": [.limits]; case "names": [.names]; case "send": [.send]; case "look": [.look]; case "check": [.check]; case "practice": [.press, .practice]
        default: []
        }
    }()
    @State private var asksRemoveDownloads = false

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                #if os(iOS)
                keep
                playerPart
                soundPart
                storage
                #endif
                SoundsPart()
                Section {
                    NavigationLink(value: Page.look) { SettingsRow(symbol: "paintpalette.fill", colour: Theme.settings, title: Self.lookTitle, detail: store.data.settings.evening ? "Calm look from \(store.data.settings.eveningFrom):00" : "And a calm look after dark") }.accessibilityIdentifier("settings-look")
                } header: { PartHeading(text: "Look", symbol: "paintbrush.fill", colour: Theme.settings) }
                Section {
                    NavigationLink(value: Page.names) { SettingsRow(symbol: "person.fill", colour: Theme.settings, title: "Names it hears wrong", detail: store.data.liveNames.isEmpty ? "Teach it a name" : store.data.liveNames.prefix(3).map(\.right).joined(separator: ", ") + (store.data.liveNames.count > 3 ? " …" : "")) }.accessibilityIdentifier("settings-names")
                } header: { PartHeading(text: "Words", symbol: "text.quote", colour: Theme.settings) }
                Section {
                    NavigationLink(value: Page.send) { SettingsRow(symbol: "square.and.arrow.up.fill", colour: Theme.settings, title: "Send and share", detail: "PARAGON, Anna, Obsidian, everything as files") }.accessibilityIdentifier("settings-send")
                } header: { PartHeading(text: "Other apps", symbol: "square.and.arrow.up.fill", colour: Theme.settings) }
                Section {
                    NavigationLink(value: Page.check) { SettingsRow(symbol: "stethoscope", colour: Theme.settings, title: "Is all fine?", detail: Self.checkLine) }.accessibilityIdentifier("settings-check")
                    NavigationLink(value: Page.press) { SettingsRow(symbol: "hand.tap.fill", colour: Theme.settings, title: "How to press", detail: "Every way to keep a note") }.accessibilityIdentifier("settings-press")
                    NavigationLink(value: Page.limits) { SettingsRow(symbol: "checklist", colour: Theme.settings, title: "What this app can and cannot do", detail: nil) }.accessibilityIdentifier("settings-limits")
                } header: { PartHeading(text: "Good to know", symbol: "lightbulb.fill", colour: Theme.settings) }
                Section {
                    SettingsRow(symbol: "icloud.fill", colour: Theme.settings, title: store.cloudLine, detail: store.lastSynced.map { "Last read \($0.formatted(date: .omitted, time: .shortened))" })
                        .accessibilityIdentifier("settings-cloud")
                    if store.isCloudOff { CloudSettingsButton() }
                    if store.inCloud {
                        Button { store.syncNow() } label: { SettingsRow(symbol: "arrow.triangle.2.circlepath", colour: Theme.settings, title: store.syncing ? "Syncing…" : "Sync now", detail: nil) }
                            .buttonStyle(.plain).disabled(store.syncing).accessibilityIdentifier("settings-sync")
                    }
                    NavigationLink(value: Page.copies) { SettingsRow(symbol: "lifepreserver.fill", colour: Theme.settings, title: "Safety copies", detail: "One a day") }.accessibilityIdentifier("settings-copies")
                } header: { PartHeading(text: "iCloud", symbol: "icloud.fill", colour: Theme.settings) }
                Section {
                    NavigationLink(value: Page.guide) { SettingsRow(symbol: "book.fill", colour: Theme.settings, title: "How it works", detail: "With Signs in this app") }.accessibilityIdentifier("settings-guide")
                    NavigationLink(value: Page.news) { SettingsRow(symbol: "gift.fill", colour: Theme.settings, title: "What's new", detail: nil) }.accessibilityIdentifier("settings-whatsnew")
                } header: { PartHeading(text: "About", symbol: "info.circle.fill", colour: Theme.settings) } footer: { Text("Version \(AppVersion.text)").accessibilityIdentifier("settings-version") }
            }
            .formStyle(.grouped).navigationTitle("Settings").inlineTitle()
            .navigationDestination(for: Page.self) { p in
                switch p {
                case .copies: SafetyCopiesScreen()
                case .guide: GuideView()
                case .news: WhatsNewView()
                case .press: HowToPressScreen()
                case .limits: LimitsScreen()
                case .names: NamesScreen()
                case .send: SendScreen()
                case .look: LookScreen()
                case .check: CheckScreen()
                case .practice:
                    #if os(iOS)
                    PracticeScreen()
                    #else
                    EmptyView()
                    #endif
                }
            }
            .toolbar { if isSheet { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.mainButton(Theme.note).accessibilityIdentifier("settings-done") } } }
            .confirmationDialog("Remove all downloads?", isPresented: $asksRemoveDownloads, titleVisibility: .visible) {
                Button("Remove all downloads") { removeDownloads() }.accessibilityIdentifier("settings-remove-downloads-yes")
                Button("Cancel", role: .cancel) {}
            } message: { Text("The episodes stay in your shows and can be loaded again. Your notes and their sound bits stay.") }
        }
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 14) }
        .screenID("settings-screen")
    }

    #if os(iOS)
    static let lookTitle = "Colours and icon", checkLine = "Headphones, microphone, words, iCloud"
    #else
    static let lookTitle = "Colours", checkLine = "Whether iCloud works"
    #endif

    // MARK: What he can set (iPhone and iPad; the Mac does not listen)

    private var keep: some View {
        Section {
            choice("Seconds before the press", [15, 30, 45, 60], Int(store.data.settings.secondsBefore.rounded()), id: "settings-before") { v in store.editSettings { $0.secondsBefore = Double(v) } }
            choice("Seconds after the press", [0, 15, 30], Int(store.data.settings.secondsAfter.rounded()), id: "settings-after") { v in store.editSettings { $0.secondsAfter = Double(v) } }
            Toggle("A voice says Kept", isOn: Binding(get: { store.data.settings.sayKept }, set: { v in store.editSettings { $0.sayKept = v } }))
                .tint(Theme.settings).accessibilityIdentifier("settings-say-kept")
            Toggle("A short buzz", isOn: Binding(get: { store.data.settings.buzz }, set: { v in store.editSettings { $0.buzz = v } }))
                .tint(Theme.settings).accessibilityIdentifier("settings-buzz")
            Toggle("Ask for my spoken comment", isOn: Binding(get: { store.data.settings.askComment }, set: { v in store.editSettings { $0.askComment = v } }))
                .tint(Theme.settings).accessibilityIdentifier("settings-ask-comment")
        } header: { PartHeading(text: "Keep", symbol: "bookmark.fill", colour: Theme.settings) } footer: {
            Text("After the press the podcast waits a moment for your comment, then carries on.")
        }
    }

    private var playerPart: some View {
        Section {
            Stepper(value: Binding(get: { store.data.settings.speed }, set: { v in store.editSettings { $0.speed = AppSettings.speed(v) } }), in: AppSettings.speeds, step: 0.1) {
                HStack { Text("Speed"); Spacer(minLength: 8); Text(ListenText.speed(store.data.settings.speed)).monospacedDigit().foregroundStyle(.secondary) }
            }
            .accessibilityIdentifier("settings-speed")
            choice("Jump back", Jump.choices, store.data.settings.jumpBack, id: "settings-jump-back") { v in store.editSettings { $0.jumpBack = v } }
            choice("Jump ahead", Jump.choices, store.data.settings.jumpAhead, id: "settings-jump-ahead") { v in store.editSettings { $0.jumpAhead = v } }
            choice("Back after a pause", StepBack.choices, store.data.settings.stepBack, id: "settings-step-back") { v in store.editSettings { $0.stepBack = v } }
        } header: { PartHeading(text: "Player", symbol: "play.circle.fill", colour: Theme.settings) } footer: { Text("Jumps in seconds. A show can have its own speed: open the show, Show settings.") }
    }

    private var soundPart: some View {
        Section { SoundSwitches().tint(Theme.settings) } header: { PartHeading(text: "Sound", symbol: "waveform", colour: Theme.settings) } footer: {
            Text("Skip silence works once the episode is on the iPhone. Clearer voices helps in traffic and wind.")
        }
    }

    private var storage: some View {
        Section {
            choice("Kept per show", [1, 3, 5, 10], store.data.settings.downloadsPerShow, id: "settings-per-show") { v in store.editSettings { $0.downloadsPerShow = v } }
            Spread {
                Text("Over the mobile network")
            } second: {
                Picker("Over the mobile network", selection: Binding(get: { store.data.settings.mobileDownloads }, set: { v in store.editSettings { $0.mobile = v.rawValue } })) {
                    ForEach(MobileDownloads.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityIdentifier("settings-mobile")
            }
            Spread {
                SettingsRow(symbol: "internaldrive.fill", colour: Theme.settings, title: "Downloads on this iPhone", detail: SizeText.text(downloads.bytesUsed)).accessibilityIdentifier("settings-storage")
            } second: {
                if downloads.bytesUsed > 0 { RemoveButton(text: "Remove all downloads") { asksRemoveDownloads = true }.fixedSize().accessibilityIdentifier("settings-remove-downloads") }
            }
        } header: { PartHeading(text: "Downloads", symbol: "arrow.down.circle.fill", colour: Theme.settings) } footer: {
            Text("For new episodes that come by themselves. Small: up to 60 MB, about an hour. An episode you tap comes over any network.")
        }
    }

    /// A few fixed values to choose from, beside the name of the setting.
    private func choice(_ title: String, _ values: [Int], _ current: Int, id: String, set: @escaping (Int) -> Void) -> some View {
        Spread {
            Text(title)
        } second: {
            Picker(title, selection: Binding(get: { current }, set: { set($0) })) {
                ForEach(values, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityIdentifier(id)
        }
    }

    /// Everything but the episode in the player and what a waiting note still needs.
    private func removeDownloads() {
        downloads.removeAll()
        store.say("Downloads removed")
    }
}

/// Every way to keep a note, and what the double press does.
struct HowToPressScreen: View {
    private struct Way: Identifiable { let id, symbol, title: String; let lines: [String]; var keeps = true }
    @Environment(Store.self) private var store
    private var ways: [Way] { let double = store.data.settings.doubleKeeps; return [
        Way(id: "airpods", symbol: "airpodspro", title: double ? "AirPods: double press" : "AirPods: triple press", lines: [double ? "Press the stem twice." : "Press the stem three times."]),
        Way(id: "garmin", symbol: "applewatch", title: double ? "Garmin watch: the skip button" : "Garmin watch: the back button", lines: [double ? "In the watch’s music controls, press skip (next track)." : "In the watch’s music controls, press back (previous track)."]),
        Way(id: "lock", symbol: "lock.fill", title: "Lock Screen button", lines: [
            "1. Hold a finger on the Lock Screen and tap Customise.",
            "2. Take out one of the two round buttons at the bottom, tap the empty place and choose Keep from Podcast Notes.",
            "3. Tap Done.",
        ]),
        Way(id: "action", symbol: "button.programmable", title: "Action button", lines: ["In the iPhone’s Settings: Action Button, then Shortcut, then choose Keep That from Podcast Notes."]),
        Way(id: "siri", symbol: "waveform", title: "Siri", lines: ["Say “Keep that in Podcast Notes”."]),
        Way(id: "button", symbol: "bookmark.fill", title: "The Keep button", lines: ["Keep, in the player. The Keep in the small player does the same."]),
        Way(id: "double", symbol: "goforward", title: double ? "Triple press and the Garmin back button" : "Double press and the Garmin skip button", lines: ["They jump \(store.data.settings.jumpAhead) seconds ahead. They keep nothing."], keeps: false),
    ] }
    var body: some View {
        Form {
            #if os(iOS)
            Section {
                Spread {
                    Text("Keeps a note")
                } second: {
                    Picker("Keeps a note", selection: Binding(get: { store.data.settings.doubleKeeps }, set: { v in store.editSettings { $0.doubleKeeps = v } })) {
                        Text("Double press").tag(true); Text("Triple press").tag(false)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityIdentifier("press-which")
                }
                NavigationLink(value: SettingsScreen.Page.practice) { SettingsRow(symbol: "hand.tap.fill", colour: Theme.keep, title: "Practise", detail: "Press, and see that it arrives") }.accessibilityIdentifier("press-practice")
            } header: { PartHeading(text: "Headphones and watch", symbol: "headphones", colour: Theme.settings) } footer: { Text("The other one jumps \(store.data.settings.jumpAhead) seconds ahead.") }
            #endif
            Section {
                ForEach(ways.filter(\.keeps)) { row($0) }
            } header: { PartHeading(text: "These keep a note", symbol: "bookmark.fill", colour: Theme.keep) } footer: {
                Text("Each keeps the last half minute (or what you set) of what is playing in Podcast Notes. Press again within 5 seconds and the note begins half a minute earlier.")
            }
            Section {
                ForEach(ways.filter { !$0.keeps }) { row($0) }
            } header: { PartHeading(text: "These do not", symbol: "goforward", colour: Theme.settings) }
        }
        .formStyle(.grouped).tightPage().navigationTitle("How to press").inlineTitle().screenID("press-screen")
    }
    private func row(_ way: Way) -> some View {
        HStack(alignment: .top, spacing: 8) {
            IconBadge(symbol: way.symbol, colour: way.keeps ? Theme.keep : Theme.settings, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(way.title)
                ForEach(way.lines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier("press-\(way.id)")
    }
}

/// What this app can and cannot do, in plain lines.
struct LimitsScreen: View {
    private let lines: [(id: String, symbol: String, title: String, detail: String)] = [
        ("here", "headphones", "Only podcasts played in Podcast Notes", "A press while another app plays keeps nothing."),
        ("device", "iphone", "The words are made on this iPhone", "Your sound is sent nowhere, and it costs nothing. A show’s own transcript is fetched from the show."),
        ("swedish", "waveform", "Swedish words may be less exact", "They come from Apple’s dictation. When no words can be made, the note keeps its sound and its time."),
        ("later", "clock", "The words appear a little after the press", "The sound is kept at once; the words follow."),
        ("mac", "laptopcomputer", "The Mac reads and searches", "Listening is on the iPhone and iPad. The Mac plays a note’s sound bit."),
    ]
    var body: some View {
        Form {
            Section {
                ForEach(lines, id: \.id) { line in
                    SettingsRow(symbol: line.symbol, colour: Theme.settings, title: line.title, detail: line.detail).accessibilityIdentifier("limits-\(line.id)")
                }
            }
        }
        .formStyle(.grouped).tightPage().navigationTitle("Can and cannot").inlineTitle().screenID("limits-screen")
    }
}

/// A row of Settings: a coloured symbol, a short heading, its detail in grey under it.
struct SettingsRow: View {
    var symbol: String
    var colour: Color
    var title: String
    var detail: String?
    var body: some View {
        HStack(spacing: 8) {
            IconBadge(symbol: symbol, colour: colour, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).fixedSize(horizontal: false, vertical: true)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// The safety copies: make one now, or put everything back as it was in one (after keeping a copy of now).
struct SafetyCopiesScreen: View {
    @Environment(Store.self) private var store
    @State private var restoreURL: URL?
    @State private var note = ""
    @State private var holds: [URL: String] = [:]
    @State private var again = 0

    var body: some View {
        Form {
            Section {
                Button { note = store.writeCopy(named: "Copy") ? "A copy was made and checked." : "The copy could not be made." } label: { Label("Make a copy now", systemImage: "plus") }.accessibilityIdentifier("copies-make")
                if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("copies-note") }
            }
            Section {
                ForEach(store.safetyCopies, id: \.self) { url in
                    Button { restoreURL = url } label: {
                        SettingsRow(symbol: "lifepreserver.fill", colour: Theme.settings, title: url.deletingPathExtension().lastPathComponent, detail: holds[url] ?? "Reading…")
                    }
                    .buttonStyle(.plain)
                }
            } header: { Text("Put back").textCase(nil) } footer: {
                Text(store.safetyCopies.isEmpty ? "None yet. The first is made with your first save of the day." : "Choose a copy to put everything back as it was then. A copy of how it is now is kept first.")
            }
        }
        .formStyle(.grouped).navigationTitle("Safety copies").inlineTitle().screenID("copies-screen")
        .onAppear { store.refreshCopies() }
        .task(id: "\(store.safetyCopies.count) \(store.safetyCopies.first?.lastPathComponent ?? "") \(again)") {
            for u in store.safetyCopies {
                let line = await Task.detached(priority: .userInitiated) { () -> String in
                    guard Copies.isOnDevice(u) else { try? FileManager.default.startDownloadingUbiquitousItem(at: u); return "Still coming from iCloud" }
                    guard let raw = try? Data(contentsOf: u), let d = try? JSONDecoder.app.decode(Library.self, from: raw) else { return "Cannot be read" }
                    return "\(count(d.liveNotes.count, "note")), \(count(d.liveShows.count, "show"))"
                }.value
                if Task.isCancelled { return }
                holds[u] = line
            }
        }
        .confirmationDialog("Put everything back as it was in this copy?", isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }), titleVisibility: .visible, presenting: restoreURL) { u in
            Button("Put back") {
                if !Copies.isOnDevice(u) {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: u)
                    note = "This copy is still coming from iCloud. Try again in a moment."
                    Task { try? await Task.sleep(nanoseconds: 3_000_000_000); again += 1 }
                    return
                }
                note = store.restore(from: u) ? "Put back. A copy of before was kept." : "It could not be put back."
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("A copy of how it is now is kept first, so this can be undone.") }
    }
}
