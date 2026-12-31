import WidgetKit
import SwiftUI
import AppIntents

// The Lock Screen / Control Centre button "Keep". 🚧 0.1 foundation: a placeholder that compiles; the engine lane
// fills it in (what it shows while nothing is playing). The intent itself is in Shared/KeepIntent.swift.

@main
struct PodcastNotesControls: WidgetBundle {
    var body: some Widget { KeepControl() }
}

struct KeepControl: ControlWidget {
    static let kind = "com.schabbauer.AMSPodcastNotes.Keep"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: KeepControl.kind) {
            ControlWidgetButton(action: KeepNoteIntent()) { Label("Keep", systemImage: "bookmark.fill") }
        }
        .displayName("Keep")
        .description("Keeps the last half minute of the podcast as a note.")
    }
}
