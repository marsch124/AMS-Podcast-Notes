#if os(iOS)
import SwiftUI
import PodcastCore

/// The player as a page on top, opened from the small player: the show's cover and its colour, the time line,
/// Apple's transport symbols, ONE main button (Keep), and speed, sleep and queue at the foot.
struct PlayerSheet: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var said: String? = Store.isSample && LaunchArg.has("-kept") ? "Kept" : nil
    @State private var round = 0
    @State private var showsSpeed = false

    var body: some View {
        Group {
            if let now = player.current { page(now) } else { ContentUnavailableView("Nothing is playing", systemImage: "play.circle", description: Text("Choose an episode from your shows.")) }
        }
        .presentationDragIndicator(.visible)
        .onAppear { PictureArgs.apply(player) }
        .onChange(of: player.lastKeepMessage) { _, new in if let new { flash(new) } }
        .screenID("player-sheet")
    }

    private func page(_ now: PlayingEpisode) -> some View {
        let tone = Cover.colour(now.show.title)
        return GeometryReader { geo in
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                Artwork(url: now.artwork, seed: now.show.title, size: min(geo.size.width - 56, geo.size.height * 0.42))
                    .scaleEffect(player.isPlaying ? 1 : 0.9).animation(.spring(duration: 0.35), value: player.isPlaying)
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
                Spacer(minLength: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(now.episode.title).font(.title2.bold()).lineLimit(2).accessibilityAddTraits(.isHeader).accessibilityIdentifier("listen-title")
                    Text([now.show.title, now.episode.date.map { DayText.brief($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                        .foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TimeLine(position: player.position, duration: player.duration, marks: player.notesKeptInCurrent, onColour: true) { player.seek(to: $0) }.padding(.top, 10)
                HStack {
                    Spacer()
                    Button { player.jump(by: -15) } label: { Image(systemName: "gobackward.15").font(.title).frame(width: 60, height: 60) }.accessibilityLabel("Back 15 seconds")
                    Spacer()
                    Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 44)).frame(width: 76, height: 68).contentTransition(.symbolEffect(.replace)) }
                        .accessibilityLabel(player.isPlaying ? "Pause" : "Play").accessibilityIdentifier("listen-play")
                    Spacer()
                    Button { player.jump(by: 30) } label: { Image(systemName: "goforward.30").font(.title).frame(width: 60, height: 60) }.accessibilityLabel("Ahead 30 seconds")
                    Spacer()
                }
                .buttonStyle(.plain).padding(.vertical, 6)
                Button { player.keep(from: .button); if let m = player.lastKeepMessage { flash(m) } } label: {
                    Label(player.isListeningForComment ? "Say your comment, or wait" : said ?? ListenText.keepButton(secondsBefore: store.data.settings.secondsBefore),
                          systemImage: said == nil && !player.isListeningForComment ? "bookmark" : "bookmark.fill")
                        .font(.headline).frame(maxWidth: .infinity).contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.glassProminent).tint(Color(hex: "FFC53D")).foregroundStyle(.black).controlSize(.extraLarge)
                .accessibilityIdentifier("listen-keep")
                Spacer(minLength: 14)
                foot
            }
            .padding(.horizontal, 28).padding(.bottom, 6)
        }
        .foregroundStyle(.white)
        .background { LinearGradient(colors: [tone.mix(with: .black, by: 0.18), tone.mix(with: .black, by: 0.62)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
    }

    /// Speed, sleep and queue: a symbol with its word, on one piece of glass.
    private var foot: some View {
        HStack(spacing: 0) {
            Button { showsSpeed = true } label: { footLabel(ListenText.speed(player.speed) + "×", "Speed") }
                .popover(isPresented: $showsSpeed) { SpeedPicker().presentationCompactAdaptation(.popover) }.accessibilityIdentifier("listen-speed")
            Menu {
                Button("Off") { player.setSleep(minutes: nil) }
                ForEach([15, 30, 45, 60], id: \.self) { m in Button("\(m) min") { player.setSleep(minutes: m) } }
                Button("End of episode") { player.setSleepAtEndOfEpisode() }
            } label: { footLabel(nil, "Sleep", symbol: "moon.zzz") }.accessibilityIdentifier("listen-sleep")
            Button { dismiss(); desk.part = .queue } label: { footLabel(nil, "Queue", symbol: "list.bullet") }.accessibilityIdentifier("listen-queue")
        }
        .buttonStyle(.plain).padding(.vertical, 6).glassEffect(.regular, in: Capsule())
    }
    private func footLabel(_ text: String?, _ word: String, symbol: String = "") -> some View {
        VStack(spacing: 1) {
            if let text { Text(text).font(.headline).monospacedDigit().frame(height: 24) } else { Image(systemName: symbol).font(.title3).frame(height: 24) }
            Text(word).font(.caption)
        }
        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
    }
    private func flash(_ text: String) {
        said = text; round += 1; let mine = round
        Task { try? await Task.sleep(for: .seconds(4)); if mine == round { said = nil } }
    }
}

/// The small player in Apple's own place for it: the glass above the tab bar. A tap opens the player.
struct SmallPlayer: View {
    @Environment(Player.self) private var player
    @Environment(Desk.self) private var desk
    @Environment(\.tabViewBottomAccessoryPlacement) private var place
    @Environment(\.colorScheme) private var scheme
    @State private var said = false
    var body: some View {
        HStack(spacing: 10) {
            if let now = player.current {
                Button { desk.showsPlayer = true } label: {
                    HStack(spacing: 10) {
                        Artwork(url: now.artwork, seed: now.show.title, size: 30)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(now.episode.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            if place != .inline { Text(said ? "Kept" : ListenText.remaining(position: player.position, duration: player.duration).replacingOccurrences(of: "−", with: "") + " left").font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Open the player: \(now.episode.title)").accessibilityIdentifier("mini-open")
                Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play").accessibilityIdentifier("mini-play")
                Button { player.keep(from: .button); said = true; Task { try? await Task.sleep(for: .seconds(4)); said = false } } label: {
                    Label("Keep", systemImage: said ? "bookmark.fill" : "bookmark").labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(Theme.keep, scheme)).frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("mini-keep")
            } else {
                Label("Nothing is playing", systemImage: "play.circle").font(.subheadline).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain).padding(.horizontal, 14)
        .onAppear { PictureArgs.apply(player) }
    }
}

/// Search, in its own place at the end of the tab bar: the notes by any word.
struct SearchScreen: View {
    @Environment(Store.self) private var store
    @State private var query = LaunchArg.value("-search") ?? ""
    var body: some View {
        NavigationStack {
            let found = query.trimmed.isEmpty ? [] : NoteSearch.filter(store.data.liveNotes, query)
            List(found) { note in
                NavigationLink { NoteScreen(noteID: note.id) } label: {
                    VStack(alignment: .leading, spacing: 2) { Text(note.firstLine ?? "Note").lineLimit(2); Text(note.episodeTitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            .overlay {
                if query.trimmed.isEmpty { ContentUnavailableView("Search your notes", systemImage: "magnifyingglass", description: Text("Any word in a note, a comment or a title.")) }
                else if found.isEmpty { ContentUnavailableView.search(text: query) }
            }
            .navigationTitle("Search").searchable(text: $query, prompt: "Notes and shows")
        }
    }
}
#endif

/// Invented covers for the sample shows, each with a colour of its own.
enum Cover {
    private static let all: [(String, Color, String)] = [("Morning", Color(hex: "C27A1A"), "sun.horizon.fill"), ("Miles", Color(hex: "2F62C9"), "figure.run"),
                                                         ("Kväll", Color(hex: "6A45B8"), "moon.stars.fill"), ("Werk", Color(hex: "3C7A3A"), "hammer.fill")]
    static func colour(_ title: String) -> Color { all.first { title.contains($0.0) }?.1 ?? Color(hex: "4B4FBF") }
    static func symbol(_ title: String) -> String { all.first { title.contains($0.0) }?.2 ?? "mic.fill" }
}
