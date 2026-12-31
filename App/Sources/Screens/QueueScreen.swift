import SwiftUI
import PodcastCore

/// Queue: what plays next, dragged into order. 🚧 PLACEHOLDER (0.1 foundation): the screens lane replaces this file.
struct QueueScreen: View {
    @Environment(Store.self) private var store
    var body: some View {
        NavigationStack {
            List {
                StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                Section {
                    ForEach(store.data.queued) { e in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title)
                            Text((store.data.show(e.showID)?.title ?? "") + " · " + TimeText.length(e.duration)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine).accessibilityIdentifier("queue-\(e.id)")
                    }
                    if store.data.queued.isEmpty { Text("The queue is empty.").foregroundStyle(.secondary).accessibilityIdentifier("queue-empty") }
                } header: { PartHeading(text: "Up next", symbol: Part.queue.symbol, colour: Theme.shows) }
            }
            .navigationTitle("Queue").inlineTitle()
        }
        .screenID("queue-screen")
    }
}
