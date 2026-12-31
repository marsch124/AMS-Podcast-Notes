import SwiftUI
import PodcastCore

/// Shows: his podcasts and their episodes; the gear opens Settings on the iPhone.
/// 🚧 PLACEHOLDER (0.1 foundation): the screens lane replaces this file.
struct ShowsScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(\.horizontalSizeClass) private var width
    var body: some View {
        NavigationStack {
            List {
                StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                Section {
                    ForEach(store.data.liveShows) { show in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(show.title)
                            if !show.author.isEmpty { Text(show.author).font(.subheadline).foregroundStyle(.secondary) }
                        }
                        .accessibilityElement(children: .combine).accessibilityIdentifier("show-\(show.id)")
                    }
                    if store.data.liveShows.isEmpty { Text("No shows yet.").foregroundStyle(.secondary).accessibilityIdentifier("shows-empty") }
                } header: { PartHeading(text: "Shows", symbol: Part.shows.symbol, colour: Theme.shows) }
            }
            .navigationTitle("Shows").inlineTitle()
            .toolbar {
                // The side bar has Settings itself.
                if width == .compact {
                    ToolbarItem(placement: .primaryAction) {
                        Button { desk.showsSettings = true } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Settings").accessibilityIdentifier("shows-settings")
                    }
                }
            }
        }
        .screenID("shows-screen")
    }
}
