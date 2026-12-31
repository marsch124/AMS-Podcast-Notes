import AppIntents

// Compiled into the app AND into the Controls extension, so the Lock Screen / Control Centre button, Siri and the
// Action button all run the very same intent — inside the app's own process (an `AudioPlaybackIntent` does, also
// with the iPhone locked and the podcast playing), where the player lives. The extension only draws the button.

/// The door from the intent to the player. The app sets `keep` once at its start; in the extension it stays nil.
@MainActor
enum KeepDoor {
    /// Keeps a note of what is playing now; gives back the short line for the person ("Kept", "Nothing is playing").
    static var keep: (() -> String)?
}

/// "Keep that": the last half minute of what is playing becomes a note.
struct KeepNoteIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Keep That"
    static let description = IntentDescription("Keeps the last half minute of the podcast as a note.")
    /// It never brings the app to the front: he is running, cycling or driving.
    static let openAppWhenRun = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // The answer line ("Kept", "Nothing is playing", "Not kept …") is what Siri says and what Shortcuts
        // shows. The app's own voice is silent while Siri holds the sound, so nothing is said twice.
        let line = KeepDoor.keep?() ?? ""
        return .result(dialog: IntentDialog(stringLiteral: line.isEmpty ? "Kept" : line))
    }
}
