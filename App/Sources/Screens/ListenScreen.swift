import SwiftUI
import PodcastCore

/// Listen: the player. 🚧 PLACEHOLDER (0.1 foundation): the screens lane replaces this file.
struct ListenScreen: View {
    @Environment(Player.self) private var player
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        NavigationStack {
            List {
                StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                if let now = player.current {
                    Section {
                        Text(now.episode.title).font(.headline)
                        Text(now.show.title).font(.subheadline).foregroundStyle(.secondary)
                        Text(TimeText.text(player.position) + " of " + TimeText.text(player.duration)).monospacedDigit().accessibilityIdentifier("listen-time")
                        Button { player.keep(from: .button) } label: { Label("Keep", systemImage: "bookmark.fill") }
                            .mainButton(Theme.keep).accessibilityIdentifier("listen-keep")
                        if let said = player.lastKeepMessage { Text(said).font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("listen-kept") }
                    } header: { PartHeading(text: "Now playing", symbol: Part.listen.symbol, colour: Theme.listen) }
                } else {
                    Text("Nothing is playing.").foregroundStyle(.secondary).accessibilityIdentifier("listen-empty")
                }
            }
            .navigationTitle("Listen").inlineTitle()
        }
        .screenID("listen-screen")
    }
}
