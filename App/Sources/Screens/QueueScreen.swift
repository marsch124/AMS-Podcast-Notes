import SwiftUI
import PodcastCore

/// Queue: what plays next, in order. Hold a row and drag to arrange; swipe to take one out; a tap plays it now.
struct QueueScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(Downloads.self) private var downloads

    var body: some View {
        NavigationStack {
            let queued = store.data.queued
            List {
                StorageRow()
                if queued.isEmpty {
                    empty
                } else {
                    Section {
                        ForEach(queued) { e in row(e) }
                            .onMove { from, to in
                                guard let i = from.first, queued.indices.contains(i) else { return }
                                store.queueMove(queued[i].id, to: to > i ? to - 1 : to)
                            }
                    } header: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            PartHeading(text: "Up next", symbol: Part.queue.symbol, colour: Theme.shows)
                            Text(count(queued.count, "episode") + " · " + TimeText.length(queued.reduce(0) { $0 + left($1) }))
                                .font(.subheadline).quietDetail().textCase(nil).accessibilityIdentifier("queue-sum")
                        }
                    } footer: {
                        #if os(macOS)
                        Text("Drag to arrange.").accessibilityIdentifier("queue-hint")
                        #else
                        Text("Tap plays now. Hold and drag to arrange. Swipe to take one out.").accessibilityIdentifier("queue-hint")
                        #endif
                    }
                }
            }
            
            .navigationTitle("Queue")
        }
        .screenID("queue-screen")
    }

    private func left(_ e: EpisodeMark) -> Double { max(0, e.duration - e.position) }

    private func row(_ e: EpisodeMark) -> some View {
        let show = store.data.show(e.showID)
        return Button { play(e) } label: {
            HStack(spacing: 8) {
                Artwork(address: show?.artwork ?? "", seed: show?.title ?? "", size: 48, colour: Theme.shows)
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.title).lineLimit(2)
                    Text([show?.title ?? "", e.position > 0 && e.duration > e.position ? TimeText.length(left(e)) + " left" : e.duration > 0 ? TimeText.length(e.duration) : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    if let part = EpisodeLine.part(position: e.position, duration: e.duration, played: e.played) { HeardBar(part: part) }
                }
                Spacer(minLength: 4)
                DownloadMark(state: downloads.state(of: e.id))
                #if os(iOS)
                // The sign for "this row can be dragged". On the Mac every row can, and no handle is shown.
                Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true)
                #endif
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("queue-\(e.id)")
        .swipeActions(edge: .trailing) {
            Button("Take out") { store.queueRemove(e.id) }.tint(Theme.settings)
        }
        .contextMenu {
            Button { play(e) } label: { Label("Play now", systemImage: "play") }
            Button { store.queueMove(e.id, to: 0) } label: { Label("Play next", systemImage: "text.insert") }
            Button { store.queueRemove(e.id) } label: { Label("Take out of the queue", systemImage: "text.badge.minus") }
        }
    }

    private func play(_ e: EpisodeMark) {
        store.queueTake(e.id)
        player.play(e)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("The queue is empty").font(.headline)
            Text("Open a show, then swipe or hold an episode: Add to queue.").font(.subheadline).foregroundStyle(.secondary)
            Button { desk.part = .shows } label: { Label("Go to Shows", systemImage: Part.shows.symbol) }.mainButton(Theme.shows).accessibilityIdentifier("queue-to-shows")
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("queue-empty")
    }
}
