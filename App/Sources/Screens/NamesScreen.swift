import SwiftUI
import PodcastCore

/// Names he teaches the app: what it hears, and how it is written.
struct NamesScreen: View {
    @Environment(Store.self) private var store
    @State private var editing: Edited?
    private struct Edited: Identifiable { var fix: NameFix; var isNew: Bool; var id: String { fix.id } }

    var body: some View {
        Form {
            Section {
                ForEach(store.data.liveNames) { n in
                    Button { editing = Edited(fix: n, isNew: false) } label: {
                        SettingsRow(symbol: "person.fill", colour: Theme.note, title: n.right, detail: n.heard.isEmpty ? "The iPhone listens for it" : "when it hears “\(n.heard)”")
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("name-\(n.id)")
                    .swipeActions { Button("Remove", systemImage: "trash") { store.removeName(n.id) }.tint(Theme.settings) }
                    .contextMenu { Button("Remove", systemImage: "trash") { store.removeName(n.id) } }
                }
                Button("Add a name", systemImage: "plus") { editing = Edited(fix: NameFix(heard: "", right: ""), isNew: true) }.accessibilityIdentifier("names-add")
            } footer: { Text("It counts for new notes. For an old one, choose Make the words again.") }
        }
        .formStyle(.grouped).tightPage().tint(Theme.note).navigationTitle("Names it hears wrong").inlineTitle().screenID("names-screen")
        .sheet(item: $editing) { NameEditor(fix: $0.fix, isNew: $0.isNew).notSavedAlert().testLook() }
        .onAppear { if PictureArgs.sheet("name") { editing = Edited(fix: store.data.liveNames.first ?? NameFix(heard: "", right: ""), isNew: false) } }
    }
}

private struct NameEditor: View {
    @State var fix: NameFix
    var isNew: Bool
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    private var ready: Bool { !fix.right.trimmed.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("The name", text: $fix.right, prompt: Text("Tove Halden")).multilineTextAlignment(.leading).textFieldStyle(.seen).focused($typing).autocorrectionDisabled().labelsHidden().accessibilityIdentifier("name-right") } header: { Text("Write it like this").textCase(nil) }
                Section { TextField("What it hears", text: $fix.heard, prompt: Text("to veh holden")).multilineTextAlignment(.leading).textFieldStyle(.seen).autocorrectionDisabled().labelsHidden().accessibilityIdentifier("name-heard") } header: { Text("When it hears").textCase(nil) } footer: { Text("Leave it empty if you do not know: the iPhone then listens for the name.") }
                #if os(macOS)
                if !isNew { RemoveButton(text: "Remove") { if store.removeName(fix.id) { dismiss() } } }
                #endif
            }
            .formStyle(.grouped).tightPage().navigationTitle(isNew ? "New name" : "Name").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("name-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.mainButton(Theme.note, ready: ready).keyboardShortcut(.return, modifiers: .command).accessibilityIdentifier("name-save")
                }
            }
        }
        .macSheet(width: 400, height: 300)
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
        .onAppear { if isNew { typing = true } }
        .screenID("name-screen")
    }
    private func save() {
        guard ready else { typing = true; return }
        fix.right = fix.right.trimmed; fix.heard = fix.heard.trimmed
        if store.teach(fix) { dismiss() }
    }
}
