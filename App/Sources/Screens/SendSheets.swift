import SwiftUI
import PodcastCore
import UniformTypeIdentifiers

/// The pages behind the Send button of a note.
enum SendSheet: String, Identifiable, CaseIterable { case task, picture, book, anna, message, apps; var id: String { rawValue } }

extension View {
    func sendSheets(_ sheet: Binding<SendSheet?>, note: Note?, say: @escaping (String) -> Void) -> some View {
        self.sheet(item: sheet) { s in
            Group {
                if let note {
                    switch s {
                    case .task: TaskSheet(note: note)
                    case .picture: PictureSheet(note: note)
                    case .book: BookSheet(note: note)
                    case .anna: AnnaSheet { sheet.wrappedValue = nil; afterAddress(sheet, note, say) }
                    case .message, .apps:
                        #if os(iOS)
                        if s == .message { MessagePage(address: note.annaAddress, text: ShareText.text(note)) { sheet.wrappedValue = nil }.ignoresSafeArea() }
                        else { AppsPage(text: ShareText.text(note)).ignoresSafeArea().presentationDetents([.medium, .large]) }
                        #else
                        EmptyView()
                        #endif
                    }
                }
            }
            .tint(Theme.note).notSavedAlert().testLook()
        }
    }
    private func afterAddress(_ sheet: Binding<SendSheet?>, _ note: Note, _ say: @escaping (String) -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            #if os(iOS)
            if Messages.canSend { sheet.wrappedValue = .message } else { say("This device cannot send messages.") }
            #else
            if !Messages.open(to: note.annaAddress, text: ShareText.text(note)) { say("Messages did not open.") }
            #endif
        }
    }
}
private extension Note {
    /// The address as it is stored now; the sheets open on a note, the address is in the settings.
    @MainActor var annaAddress: String { AnnaBook.address }
}
/// Anna's address, for places without the store in reach.
@MainActor enum AnnaBook { static var address = "" }

/// A note as a task in PARAGON: the words, and a day.
private struct TaskSheet: View {
    var note: Note
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var words: String
    @State private var hasDay = true
    @State private var day = Calendar.current.date(byAdding: .day, value: 1, to: AppClock.now) ?? AppClock.now
    @State private var problem: String?
    @FocusState private var typing: Bool
    init(note: Note) { self.note = note; _words = State(initialValue: note.headline) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("The task", text: $words, prompt: Text("Buy running shoes"), axis: .vertical).labelsHidden().multilineTextAlignment(.leading).textFieldStyle(.seen).focused($typing).lineLimit(1...5).accessibilityIdentifier("task-words")
                } header: { Text("What to do").textCase(nil) }
                Section {
                    Toggle("With a date", isOn: $hasDay).tint(Theme.note).accessibilityIdentifier("task-has-day")
                    if hasDay { DatePicker("Day", selection: $day, displayedComponents: .date).accessibilityIdentifier("task-day") }
                } footer: { Text("It goes to PARAGON’s Inbox with a link back to this note.") }
                if let problem { Text(problem).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("task-problem") }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Task in PARAGON").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("task-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button("Send") { send() }.mainButton(Theme.note, ready: !words.trimmed.isEmpty).keyboardShortcut(.return, modifiers: .command).accessibilityIdentifier("task-send") }
            }
        }
        .macSheet(width: 420, height: 320)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
        .screenID("task-screen")
    }
    private func send() {
        let text = Paragon.taskText(words, day: hasDay ? day : nil, link: note.link)
        guard !text.isEmpty else { typing = true; return }
        guard let url = URL(string: Paragon.taskLink(text)) else { problem = "PARAGON is not on this device."; return }
        openURL(url) { opened in if opened { dismiss() } else { problem = "PARAGON is not on this device." } }
    }
}

/// A book the note names, for Reading Companion.
private struct BookSheet: View {
    var note: Note
    @Environment(Store.self) private var store
    @Environment(SendOut.self) private var out
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var author = ""
    @State private var problem: String?
    @FocusState private var typing: Bool
    private let found: [String]
    init(note: Note) { self.note = note; found = BookTip.titles(note); _title = State(initialValue: found.first ?? "") }
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Title", text: $title, prompt: Text("The Quiet Kiln")).labelsHidden().multilineTextAlignment(.leading).textFieldStyle(.seen).focused($typing).accessibilityIdentifier("book-title") } header: { Text("Title").textCase(nil) }
                Section { TextField("Author", text: $author, prompt: Text("Tove Halden")).labelsHidden().multilineTextAlignment(.leading).textFieldStyle(.seen).accessibilityIdentifier("book-author") } header: { Text("Author, if you know").textCase(nil) } footer: { Text("It becomes a wish in Reading Companion the next time you open that app.") }
                if found.count > 1 {
                    Section { ForEach(found, id: \.self) { t in Button(t) { title = t } } } header: { Text("Also named in the note").textCase(nil) }
                }
                if let problem { Text(problem).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("book-problem") }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Book tip").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("book-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button("Send") { send() }.mainButton(Theme.note, ready: !title.trimmed.isEmpty).accessibilityIdentifier("book-send") }
            }
        }
        .macSheet(width: 420, height: 320)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
        .onAppear { if title.isEmpty { typing = true } }
        .screenID("book-screen")
    }
    private func send() {
        guard !title.trimmed.isEmpty else { typing = true; return }
        problem = out.sendBook(title: title, author: author)
        if problem == nil { store.say("Sent to Reading Companion"); dismiss() }
    }
}

/// Anna's phone number or address, asked once; Settings can change it.
struct AnnaSheet: View {
    var saved: () -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @FocusState private var typing: Bool
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Phone number or e-mail", text: $address, prompt: Text(verbatim: "+46 70 000 00 00")).labelsHidden().multilineTextAlignment(.leading).textFieldStyle(.seen).focused($typing).autocorrectionDisabled().accessibilityIdentifier("anna-address")
                } header: { Text("Anna’s phone number or e-mail").textCase(nil) } footer: { Text("As in Messages. After this, one tap on Anna opens a message with the note in it.") }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Anna").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("anna-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.mainButton(Theme.note).accessibilityIdentifier("anna-save") }
            }
        }
        .macSheet(width: 420, height: 240)
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
        .onAppear { address = store.data.settings.anna; typing = true }
        .screenID("anna-screen")
    }
    private func save() {
        store.editSettings { $0.anna = address.trimmed }
        AnnaBook.address = address.trimmed
        if address.trimmed.isEmpty { dismiss() } else { saved() }
    }
}

// MARK: - A note as a picture

/// The picture itself: the cover's colour, the cover, the line, the words, and where they are from.
struct NoteCard: View {
    var note: Note
    var cover: CGImage?
    var tone: CoverTone.RGB
    var withWords: Bool
    var body: some View {
        let quote = withWords ? PictureWords.quote(note) : ""
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Group {
                    if let cover { Image(decorative: cover, scale: 1).resizable().scaledToFill() }
                    else {
                        ZStack {
                            Rectangle().fill((Store.isSample ? Cover.colour(note.showTitle) : Theme.shows).gradient)
                            Image(systemName: Store.isSample ? Cover.symbol(note.showTitle) : "mic.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                        }
                    }
                }
                .frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.showTitle).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                    Text(note.episodeTitle).font(.system(size: 14)).opacity(0.8).lineLimit(2)
                }
            }
            Text(note.headline).font(.system(size: 24, weight: .bold)).lineLimit(6)
            if !quote.isEmpty, quote != note.headline { Text("“" + quote + "”").font(.system(size: 16)).opacity(0.92) }
            Text("At " + TimeText.text(note.from) + (note.episodeDate.map { " · " + DayText.short($0) } ?? "")).font(.system(size: 13)).opacity(0.75)
        }
        .foregroundStyle(.white).padding(22).frame(width: 380, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: tone.r, green: tone.g, blue: tone.b), Color(red: tone.r * 0.62, green: tone.g * 0.62, blue: tone.b * 0.62)], startPoint: .top, endPoint: .bottom))
    }
}

private struct PictureSheet: View {
    var note: Note
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var withWords = true
    @State private var image: CGImage?
    @State private var file: URL?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let image { Image(image, scale: 3, label: Text("Picture of the note")).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).frame(maxWidth: 380).accessibilityIdentifier("picture-image") }
                    Toggle("With the words", isOn: $withWords).tint(Theme.note).frame(maxWidth: 380).accessibilityIdentifier("picture-words")
                }
                .padding(14).frame(maxWidth: .infinity)
            }
            .background(Theme.page).navigationTitle("Picture").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("picture-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    if let file { ShareLink(item: file) { Text("Share") }.mainButton(Theme.note).accessibilityIdentifier("picture-share") }
                }
            }
        }
        .macSheet(width: 460, height: 560)
        .task(id: withWords) { await draw() }
        .screenID("picture-screen")
    }
    /// Drawn once for each choice, never while the page redraws itself.
    private func draw() async {
        let url = Store.isSample ? nil : URL(string: store.data.show(note.showID)?.artwork ?? "")
        var cover: CGImage?, tone = CoverTone.plain
        if let url { cover = await Pictures.shared.get(url); tone = await Pictures.shared.tone(url) ?? .init(CoverTone.plain.r, CoverTone.plain.g, CoverTone.plain.b) }
        if Task.isCancelled { return }
        let r = ImageRenderer(content: NoteCard(note: note, cover: cover, tone: tone, withWords: withWords))
        r.scale = 3
        guard let made = r.cgImage else { return }
        // The one he shared may still be read by another app: pictures go a day later.
        let box = FileManager.default.temporaryDirectory.appendingPathComponent("Pictures", isDirectory: true), fm = FileManager.default
        for old in (try? fm.contentsOfDirectory(at: box, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where ((try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast).timeIntervalSinceNow < -86_400 { try? fm.removeItem(at: old) }
        try? fm.createDirectory(at: box, withIntermediateDirectories: true)
        let to = box.appendingPathComponent(FileName.safe(note.headline, limit: 40) + ".png")
        guard let d = CGImageDestinationCreateWithURL(to as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(d, made, nil)
        image = made; file = CGImageDestinationFinalize(d) ? to : nil
    }
}

// MARK: - Settings › Send and share

struct SendScreen: View {
    @Environment(Store.self) private var store
    @Environment(SendOut.self) private var out
    private enum Pick { case obsidian, everything }
    @State private var pick = Pick.obsidian
    @State private var picks = false
    @State private var asksAnna = false
    var body: some View {
        Form {
            Section {
                Toggle("Send every new note by itself", isOn: Binding(get: { store.data.settings.sendAllSince != nil }, set: { on in store.editSettings { $0.sendAllSince = on ? .stamp : nil } })).tint(Theme.settings).accessibilityIdentifier("send-all")
                if let p = out.paragonProblem { Text(p).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("send-all-problem") }
            } header: { PartHeading(text: "PARAGON", symbol: "arrow.up.forward.app.fill", colour: Theme.settings) } footer: { Text("From now on, once its words are there. The iPhone that kept the note sends it; PARAGON files it when it opens.") }
            Section {
                Spread { SettingsRow(symbol: "message.fill", colour: Theme.settings, title: "Anna", detail: store.data.settings.anna.isEmpty ? "No number yet" : store.data.settings.anna) } second: {
                    Button(store.data.settings.anna.isEmpty ? "Add" : "Change") { asksAnna = true }.buttonStyle(SoftButton(colour: Theme.settings)).fixedSize().accessibilityIdentifier("send-anna")
                }
            } header: { PartHeading(text: "Messages", symbol: "message.fill", colour: Theme.settings) }
            Section {
                Spread { SettingsRow(symbol: "folder.fill", colour: Theme.settings, title: out.obsidianName ?? "No folder yet", detail: out.obsidianLine) } second: {
                    HStack(spacing: 8) {
                        Button(out.obsidianName == nil ? "Choose a folder" : "Change") { pick = .obsidian; picks = true }.buttonStyle(SoftButton(colour: Theme.settings)).fixedSize().accessibilityIdentifier("send-obsidian")
                        if out.obsidianName != nil { Button("Stop") { out.stopObsidian() }.buttonStyle(SoftButton(colour: Theme.settings)).fixedSize().accessibilityIdentifier("send-obsidian-stop") }
                    }
                }
            } header: { PartHeading(text: "Obsidian: one file for each show", symbol: "doc.text.fill", colour: Theme.settings) } footer: { Text("Choose a folder in your vault. The app writes only its own files, and keeps what you write under “My own lines”. One device is enough.") }
            Section {
                Button { pick = .everything; picks = true } label: { SettingsRow(symbol: "shippingbox.fill", colour: Theme.settings, title: out.handing ? "Writing …" : "Hand over everything", detail: out.handedLine ?? "One folder of plain files: notes, sounds and shows") }
                    .buttonStyle(.plain).disabled(out.handing).accessibilityIdentifier("send-everything")
            } header: { PartHeading(text: "Everything", symbol: "shippingbox.fill", colour: Theme.settings) } footer: { Text("Any computer can read them without this app. Your notes stay here.") }
        }
        .formStyle(.grouped).tightPage().navigationTitle("Send and share").inlineTitle()
        .fileImporter(isPresented: $picks, allowedContentTypes: [.folder]) { r in
            guard case .success(let url) = r else { return }
            if pick == .obsidian { out.choose(obsidian: url) } else { out.handOver(to: url) }
        }
        .sheet(isPresented: $asksAnna) { AnnaSheet { asksAnna = false }.notSavedAlert().testLook() }
        .screenID("send-screen")
    }
}
