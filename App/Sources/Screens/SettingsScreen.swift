import SwiftUI
import PodcastCore

/// Settings: iCloud and safety copies, How it works, What's new, the version.
/// 🚧 SHELL (0.1 foundation): the screens lane adds what he can set (seconds before and after, "Kept" voice,
/// spoken comment, downloads per show, storage used) above the iCloud group.
struct SettingsScreen: View {
    var isSheet = false
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    enum Page: Hashable { case copies, guide, news }
    @State private var path: [Page] = {
        switch LaunchArg.value("-page") { case "copies": [.copies]; case "guide": [.guide]; case "news": [.news]; default: [] }
    }()

    var body: some View {
        NavigationStack(path: $path) {
            Form {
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
                switch p { case .copies: SafetyCopiesScreen(); case .guide: GuideView(); case .news: WhatsNewView() }
            }
            .toolbar { if isSheet { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.mainButton(Theme.settings).accessibilityIdentifier("settings-done") } } }
        }
        .screenID("settings-screen")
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
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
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
