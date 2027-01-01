import SwiftUI
import PodcastCore
#if os(iOS)
import UIKit
import Speech
import AVFAudio
#endif

// Settings › Colours and icon, the sounds' room, and Settings › Is all fine? (since 0.8)

/// The colours of the parts as they are now. Read by `Theme`, so every page that shows a colour follows at once.
@Observable
final class Palette: @unchecked Sendable {
    static let shared = Palette()
    private(set) var colours: [PaintPart: Color] = [:]
    private(set) var isEvening = false
    @ObservationIgnored private var chosen: [PaintPart: PaintName] = [:]
    private init() { build(PaintChoice.all([:])) }
    private func build(_ c: [PaintPart: PaintName]) {
        chosen = c
        colours = c.mapValues { n in Theme.raw(isEvening ? Evening.calm(n.pair) : n.pair) }
    }
    @MainActor func take(_ s: AppSettings, now: Date = Date()) {
        let c = PaintChoice.all(s.colours), e = Evening.isOn(s.evening, from: s.eveningFrom, now: now) || (Store.isSample && LaunchArg.has("-evening"))
        guard c != chosen || e != isEvening else { return }
        if e != isEvening { isEvening = e }
        build(c)
    }
}

/// Keeps the colours and the evening in step with the settings and the clock.
struct FollowsLook: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    /// Dark on every window and every page on top of it, and back again. (Apple's own modifier leaves an open page dark.)
    private func dress() {
        let on = Palette.shared.isEvening
        #if os(iOS)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { for w in scene.windows where w.overrideUserInterfaceStyle != (on ? .dark : .unspecified) { w.overrideUserInterfaceStyle = on ? .dark : .unspecified } }
        #else
        let want: NSAppearance? = on ? NSAppearance(named: .darkAqua) : nil
        if NSApp.appearance?.name != want?.name { NSApp.appearance = want }
        #endif
    }
    func body(content: Content) -> some View {
        let s = store.data.settings
        content
            .onAppear { dress() }
            .task(id: "\(s.colours.sorted { $0.key < $1.key })|\(s.evening)|\(s.eveningFrom)|\(phase == .active)") {
                repeat { Palette.shared.take(store.data.settings); dress(); try? await Task.sleep(for: .seconds(30)) } while !Task.isCancelled && store.data.settings.evening
            }
    }
}

struct LookScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let now = PaintChoice.all(store.data.settings.colours)
        Form {
            Section {
                ForEach(PaintPart.allCases) { part in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { Text(part.title); Spacer(minLength: 8); Text(now[part]?.title ?? "").foregroundStyle(.secondary).accessibilityIdentifier("colour-of-\(part.rawValue)") }
                        HStack(spacing: 0) {
                            ForEach(PaintName.allCases) { n in
                                let on = now[part] == n
                                Button { store.editSettings { $0.colours = PaintChoice.choosing(n, for: part, in: $0.colours) } } label: {
                                    Circle().fill(Theme.raw(n.pair)).frame(width: 24, height: 24)
                                        .overlay { if on { Circle().strokeBorder(Color.primary, lineWidth: 2.5).frame(width: 32, height: 32) } }
                                        .frame(maxWidth: .infinity, minHeight: 34).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).accessibilityLabel("\(part.title): \(n.title)").accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("colour-\(part.rawValue)-\(n.rawValue)")
                            }
                        }
                        .frame(maxWidth: 420)
                    }
                }
                if !store.data.settings.colours.isEmpty {
                    Button("Back to the first colours") { store.editSettings { $0.colours = [:] } }.buttonStyle(SoftButton(colour: Theme.settings)).accessibilityIdentifier("colours-first")
                }
            } header: { PartHeading(text: "Colours", symbol: "paintpalette.fill", colour: Theme.settings) } footer: { Text("Each part has a colour of its own. Choose one another part has, and the two change places. Keep stays gold.") }
            Section {
                Toggle("Calm look after dark", isOn: Binding(get: { store.data.settings.evening }, set: { v in store.editSettings { $0.evening = v } })).tint(Theme.settings).accessibilityIdentifier("look-evening")
                if store.data.settings.evening {
                    Spread { Text("From") } second: {
                        Picker("From", selection: Binding(get: { store.data.settings.eveningFrom }, set: { v in store.editSettings { $0.eveningFrom = v } })) { ForEach(Evening.choices, id: \.self) { Text("\($0):00").tag($0) } }
                            .pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityIdentifier("look-evening-from")
                    }
                }
            } header: { PartHeading(text: "Evening", symbol: "sunset.fill", colour: Theme.settings) } footer: { Text("Dark pages and softer, warmer colours until 6 in the morning.") }
            #if os(iOS)
            IconChoice()
            #endif
        }
        .formStyle(.grouped).tightPage().navigationTitle(SettingsScreen.lookTitle).inlineTitle().screenID("look-screen")
    }
}

#if os(iOS)
/// The icon on the Home Screen: the same drawing on six calm grounds. Each device keeps its own.
private struct IconChoice: View {
    private static let names = ["Blue", "Green", "Violet", "Copper", "Slate", "Night"]
    @State private var now = UIApplication.shared.alternateIconName?.replacingOccurrences(of: "AppIcon-", with: "") ?? "Blue"
    @State private var problem: String?
    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 8) {
                ForEach(Self.names, id: \.self) { n in
                    Button { choose(n) } label: {
                        VStack(spacing: 4) {
                            Image("icon-\(n)").resizable().frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .padding(4).overlay { if now == n { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.primary, lineWidth: 2.5) } }
                            Text(n).font(.subheadline).foregroundStyle(now == n ? .primary : .secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Icon: \(n)").accessibilityAddTraits(now == n ? .isSelected : []).accessibilityIdentifier("icon-\(n)")
                }
            }
            .padding(.vertical, 2)
            if let problem { ProblemLine(text: problem, id: "icon-problem") }
        } header: { PartHeading(text: "App icon", symbol: "app.fill", colour: Theme.settings) } footer: { Text("Only on this \(Device.word).") }
    }
    private func choose(_ n: String) {
        guard n != now else { return }
        Task {
            do { try await UIApplication.shared.setAlternateIconName(n == "Blue" ? nil : "AppIcon-" + n); now = n; problem = nil }
            catch { problem = "The icon could not be changed. Try again." }
        }
    }
}
#endif

/// Settings: how much room the sounds of the notes take, and whether they go after a year.
struct SoundsPart: View {
    @Environment(Store.self) private var store
    @State private var bytes: Int64?
    @State private var asks = false
    var body: some View {
        let n = store.data.liveNotes.count(where: \.hasSound)
        Section {
            SettingsRow(symbol: "waveform", colour: Theme.settings, title: n == 0 ? "No sounds yet" : "Sounds of \(count(n, "note"))", detail: bytes.map { SizeText.text($0) + (store.inCloud ? " in iCloud" : "") } ?? "Counting …").accessibilityIdentifier("settings-sounds")
            Toggle("Remove sounds after a year", isOn: Binding(get: { store.data.settings.soundsForAYear }, set: { v in
                if v, !store.data.soundsToRetire(now: AppClock.now).isEmpty { asks = true } else { store.editSettings { $0.soundsForAYear = v } }
            })).tint(Theme.settings).accessibilityIdentifier("settings-sounds-year")
        } header: { PartHeading(text: "Sounds of your notes", symbol: "waveform", colour: Theme.settings) } footer: { Text("The words always stay. A note without words keeps its sound.") }
        .task(id: n) {
            if Store.isSample { bytes = 4_300_000; return }
            guard let folder = store.clipsFolder else { return }
            bytes = await Task.detached(priority: .utility) {
                let keys: [URLResourceKey] = [.fileSizeKey]
                return ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []).reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: Set(keys)))?.fileSize ?? 0) }
            }.value
        }
        .confirmationDialog("Remove sounds after a year?", isPresented: $asks, titleVisibility: .visible) {
            Button("Remove them") { if store.editSettings({ $0.soundsForAYear = true }) { store.retireOldSounds() } }.accessibilityIdentifier("settings-sounds-year-yes")
            Button("Cancel", role: .cancel) {}
        } message: { Text("\(count(store.data.soundsToRetire(now: AppClock.now).count, "note")) older than a year: the sound goes now, on all your devices, and cannot be brought back. The words stay.") }
    }
}

/// Is all fine? One line for each thing a note needs, in plain words.
struct CheckScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    private enum State2 { case fine, look, open }
    private struct Row: Identifiable { var id, symbol, title, detail: String; var state: State2; var fix: String? = nil }
    @State private var rows: [Row] = []
    @State private var round = 0
    var body: some View {
        Form {
            Section {
                ForEach(rows) { r in
                    Group {
                        if let fix = r.fix {
                            Spread {
                                SettingsRow(symbol: r.symbol, colour: Theme.settings, title: r.title, detail: r.detail)
                            } second: {
                                Button(fix) { repair(r) }.buttonStyle(SoftButton(colour: Theme.settings)).fixedSize().accessibilityIdentifier("check-fix-\(r.id)")
                            }
                        } else {
                            // The one word always stands at the end of the line.
                            HStack {
                                SettingsRow(symbol: r.symbol, colour: Theme.settings, title: r.title, detail: r.detail).frame(maxWidth: .infinity, alignment: .leading)
                                Text(r.state == .fine ? "Fine" : r.state == .open ? (r.id == "icloud" ? "" : "Not now") : "Look here").foregroundStyle(r.state == .look ? Color.primary : .secondary).fontWeight(r.state == .look ? .semibold : .regular).fixedSize()
                            }
                        }
                    }
                    .accessibilityElement(children: .contain).accessibilityIdentifier("check-\(r.id)")
                }
            } footer: { Text(rows.isEmpty ? "Looking …" : rows.contains { $0.state == .look } ? "Everything else is fine." : "Nothing needs you.").accessibilityIdentifier("check-sum") }
        }
        .formStyle(.grouped).tightPage().navigationTitle("Is all fine?").inlineTitle()
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Look again") { round += 1 }.accessibilityIdentifier("check-again") } }
        .task(id: "\(round)|\(store.cloudLine)") { rows = await look() }
        .onReceive(NotificationCenter.default.publisher(for: Self.back)) { _ in round += 1 }
        .screenID("check-screen")
    }
    #if os(iOS)
    private static let back = UIApplication.didBecomeActiveNotification
    #else
    private static let back = NSApplication.didBecomeActiveNotification
    #endif

    private func repair(_ r: Row) {
        #if os(iOS)
        if r.id == "microphone", Permissions.microphone == .notAsked { Task { _ = await Permissions.askMicrophone(); round += 1 }; return }
        if r.id == "notices", r.fix == "Allow" { Notices.ask(); return }
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        #endif
    }
    private func look() async -> [Row] {
        var out: [Row] = []
        #if os(iOS)
        if Store.isSample {
            out = [Row(id: "headphones", symbol: "headphones", title: "Headphones", detail: "Connected: AirPods", state: .fine),
                   Row(id: "microphone", symbol: "mic.fill", title: "Microphone", detail: "For your comment after a press. It is switched off.", state: .look, fix: "Open Settings"),
                   Row(id: "words", symbol: "text.quote", title: "Words", detail: "Ready: English, Swedish. German comes with its first note.", state: .fine)]
        } else {
            let name = Sound.headphonesName
            out.append(Row(id: "headphones", symbol: "headphones", title: "Headphones", detail: name.map { "Connected: " + $0 } ?? "None connected. The sound comes from this \(Device.word).", state: name == nil ? .open : .fine))
            let wants = store.data.settings.askComment
            switch Permissions.microphone {
            case .allowed: out.append(Row(id: "microphone", symbol: "mic.fill", title: "Microphone", detail: "Allowed, for your comment after a press", state: .fine))
            case .notAsked: out.append(Row(id: "microphone", symbol: "mic.fill", title: "Microphone", detail: "Not asked yet", state: wants ? .look : .open, fix: wants ? "Allow" : nil))
            case .refused: out.append(Row(id: "microphone", symbol: "mic.fill", title: "Microphone", detail: wants ? "For your comment after a press. It is switched off." : "Off, and your comment is not asked for", state: wants ? .look : .open, fix: wants ? "Open Settings" : nil))
            }
            let w = await Words.ready(WordsLanguage.his)
            let here = w.here.map(WordsLanguage.name), later = w.later.map(WordsLanguage.name), never = w.never.map(WordsLanguage.name)
            let line = [here.isEmpty ? "" : "Ready: \(here.joined(separator: ", ")).", later.isEmpty ? "" : "\(later.joined(separator: ", ")) \(later.count == 1 ? "comes" : "come") with the first note.", never.isEmpty ? "" : "Not on this \(Device.word): \(never.joined(separator: ", "))."].filter { !$0.isEmpty }.joined(separator: " ")
            out.append(Row(id: "words", symbol: "text.quote", title: "Words", detail: line, state: here.isEmpty && later.isEmpty ? .look : .fine))
            if store.data.liveShows.contains(where: \.tells) {
                let p = await Notices.problem(), open = await Notices.notAsked()
                out.append(Row(id: "notices", symbol: "bell.fill", title: "Messages of new episodes", detail: p ?? (open ? "iOS has not asked you yet" : "Allowed"), state: open ? .look : p == nil ? .fine : UIDevice.current.userInterfaceIdiom == .phone ? .look : .open, fix: open ? "Allow" : p != nil && UIDevice.current.userInterfaceIdiom == .phone ? "Open Settings" : nil))
            }
        }
        #endif
        let line = store.localProblem ?? store.saveProblem ?? store.storageNotice
        out.append(Row(id: "icloud", symbol: "icloud.fill", title: "iCloud", detail: line ?? store.cloudLine, state: line != nil ? .look : store.isLookingForCloud ? .open : .fine))
        return out
    }
}
