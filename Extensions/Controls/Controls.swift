import WidgetKit
import SwiftUI
import AppIntents

// The Lock Screen / Control Centre / Action button "Keep". It only draws the button: the intent
// (Shared/KeepIntent.swift) runs in the app, where the player is. While nothing is playing the button looks the
// same; the app then answers "Nothing is playing".

@main
struct PodcastNotesControls: WidgetBundle {
    var body: some Widget { KeepControl() }
}

struct KeepControl: ControlWidget {
    static let kind = "com.schabbauer.AMSPodcastNotes.Keep"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: KeepControl.kind) {
            ControlWidgetButton(action: KeepNoteIntent()) {
                Label("Keep", systemImage: "bookmark.fill")
                Text("Last half minute")
            }
        }
        .displayName("Keep")
        .description("Keeps the last half minute of the podcast as a note.")
    }
}
