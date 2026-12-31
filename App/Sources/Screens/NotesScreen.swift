import SwiftUI
import PodcastCore

/// Notes: grouped by episode, searchable. 🚧 PLACEHOLDER (0.1 foundation): the screens lane replaces this file.
struct NotesScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List {
                StorageBanner().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                ForEach(NoteGroups.byEpisode(NoteSearch.filter(store.data.liveNotes, query))) { group in
                    Section {
                        ForEach(group.notes) { note in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(note.headline)
                                Text(note.timeText + (note.statusLine.map { " · " + $0 } ?? "")).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine).accessibilityIdentifier("note-\(note.id)")
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: 0) {
                            PartHeading(text: group.episodeTitle, symbol: Part.notes.symbol, colour: Theme.notes)
                            Text(group.showTitle).font(.subheadline).foregroundStyle(.secondary).textCase(nil)
                        }
                    }
                }
                if store.data.liveNotes.isEmpty { Text("No notes yet.").foregroundStyle(.secondary).accessibilityIdentifier("notes-empty") }
            }
            .searchable(text: $query, prompt: "Search your notes")
            .navigationTitle("Notes").inlineTitle()
        }
        .screenID("notes-screen")
    }
}
