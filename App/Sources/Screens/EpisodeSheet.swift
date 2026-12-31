#if os(iOS)
import SwiftUI
import AVKit
import PodcastCore

/// The episode in the player: its chapters (a tap jumps there) and its text, with links and times that can be tapped.
struct EpisodeSheet: View {
    @Environment(Player.self) private var player
    @Environment(EpisodeFacts.self) private var facts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            List {
                if let now = player.current, facts.episodeID == now.id {
                    Section {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(now.episode.title).font(.headline)
                            Text(now.show.title).font(.subheadline).foregroundStyle(.secondary)
                            if facts.isVideo { Text("A video. Podcast Notes plays its sound.").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("episode-video") }
                        }
                    }
                    if !facts.chapters.isEmpty { ChapterRows(chapters: facts.chapters) }
                    text
                } else {
                    Text("Nothing is playing").foregroundStyle(.secondary)
                }
            }
            .compactSections().contentMargins(.top, 8, for: .scrollContent)
            .navigationTitle("Episode").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.mainButton(Theme.listen).accessibilityIdentifier("episode-done") } }
        }
        .screenID("episode-sheet")
    }

    private var text: some View {
        Section {
            if facts.text.isEmpty {
                Text("The show gives no text for this episode.").foregroundStyle(.secondary).accessibilityIdentifier("episode-no-text")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(facts.text.lines.enumerated()), id: \.offset) { _, line in
                        Text(words(line)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .tint(Theme.ink(Theme.listen, scheme))
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == "podcast-time" else { return .systemAction }
                    if let t = Double(url.lastPathComponent) { player.seek(to: t) }
                    return .handled
                })
                .accessibilityElement(children: .contain).accessibilityIdentifier("episode-text")
            }
        } header: { PartHeading(text: "Text", symbol: "text.alignleft", colour: Theme.listen) } footer: {
            if facts.text.lines.contains(where: { $0.contains { $0.time != nil } }) { Text("Tap a time to go there, or a link to open it.") }
        }
    }
    private func words(_ line: [ShowText.Piece]) -> AttributedString {
        line.reduce(into: AttributedString()) { all, p in
            var a = AttributedString(p.text)
            if let t = p.time { a.link = URL(string: "podcast-time://at/\(Int(t))") } else if let l = p.link { a.link = URL(string: l) }
            all += a
        }
    }
}

/// The chapters. A view of its own: it follows the seconds, the long text beside it does not.
private struct ChapterRows: View {
    @Environment(Player.self) private var player
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    var chapters: [Chapter]
    var body: some View {
        let at = Chapters.index(at: player.position, in: chapters)
        return Section {
            ForEach(Array(chapters.enumerated()), id: \.offset) { i, c in
                HStack(spacing: 8) {
                    Button { player.seek(to: c.start) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(TimeText.text(c.start)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary).frame(minWidth: 52, alignment: .trailing)
                            Text(c.title).foregroundStyle(i == at ? Theme.ink(Theme.listen, scheme) : .primary).fontWeight(i == at ? .semibold : .regular).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(i == at ? .isSelected : []).accessibilityIdentifier("chapter-\(i)")
                    if let link = c.link.flatMap(URL.init(string:)) {
                        Button { openURL(link) } label: { Label("Link", systemImage: "safari") }.buttonStyle(SoftButton(colour: Theme.listen)).fixedSize()
                    }
                }
            }
        } header: { PartHeading(text: "Chapters", symbol: "list.number", colour: Theme.listen) } footer: { Text("Tap a chapter to go there.") }
    }
}

/// Apple's own list of speakers (AirPlay: the kitchen, the living room). Only Apple's button can open it, so it lies unseen over the app's sign and word.
struct SpeakerButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .clear; v.activeTintColor = .clear
        v.prioritizesVideoDevices = false
        v.accessibilityIdentifier = "listen-speaker"
        v.accessibilityLabel = "Speaker"
        return v
    }
    func updateUIView(_ v: AVRoutePickerView, context: Context) {}
}
#endif
