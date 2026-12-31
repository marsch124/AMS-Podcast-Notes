#if os(iOS)
import SwiftUI
import PodcastCore

/// Press, and see that it arrives. Nothing is kept here, and the podcast does not move.
struct PracticeScreen: View {
    @Environment(Store.self) private var store
    @Environment(Player.self) private var player
    @Environment(\.colorScheme) private var scheme
    @State private var practice = Practice()

    private struct Row: Identifiable { let press: PracticePress, symbol, title, detail: String; var id: String { press.rawValue } }
    private var rows: [Row] {
        let double = store.data.settings.doubleKeeps, keeps = "Keeps a note", jumps = "Jumps \(store.data.settings.jumpAhead) seconds ahead"
        return [
            Row(press: .previous, symbol: "3.circle.fill", title: "Triple press, or back on the watch", detail: double ? jumps : keeps),
            Row(press: .next, symbol: "2.circle.fill", title: "Double press, or skip on the watch", detail: double ? keeps : jumps),
            Row(press: .single, symbol: "1.circle.fill", title: "One press", detail: "Plays and pauses"),
            Row(press: .intent, symbol: "lock.fill", title: "Lock Screen, Action button or Siri", detail: keeps),
        ]
    }
    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(systemName: practice.last == nil ? "hand.tap.fill" : "hand.thumbsup.fill").font(.system(size: 40, weight: .semibold)).foregroundStyle(Theme.ink(Theme.keep, scheme))
                        .symbolEffect(.bounce, value: practice.arrived.values.reduce(0, +)).accessibilityHidden(true)
                    Text(!practice.isOn ? "Practice has ended" : practice.last.map { "\(name($0)) arrived" } ?? "Press now").font(.title2.bold()).accessibilityIdentifier("practice-state")
                    Text(!practice.isOn ? "Presses keep notes again" : practice.last.flatMap { l in rows.first { $0.press == l }?.detail } ?? "Headphones, watch or Lock Screen").font(.subheadline).foregroundStyle(.secondary)
                    if !practice.isOn { Button("Practise again") { practice.start(player) }.buttonStyle(SoftButton(colour: Theme.keep)).accessibilityIdentifier("practice-again") }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            Section {
                ForEach(rows) { r in
                    HStack(spacing: 8) {
                        SettingsRow(symbol: r.symbol, colour: r.detail.hasPrefix("Keeps") ? Theme.keep : Theme.settings, title: r.title, detail: r.detail)
                        if let n = practice.arrived[r.press] { Text(n == 1 ? "Arrived" : "\(n) times").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(Theme.keep, scheme)) }
                    }
                    .accessibilityElement(children: .combine).accessibilityIdentifier("practice-\(r.id)")
                }
            } footer: { Text("A soft tick plays, so that the presses come to this app. Nothing is kept here, and the podcast waits. It ends after two minutes without a press.") }
        }
        .formStyle(.grouped).tightPage().navigationTitle("Practise").inlineTitle().screenID("practice-screen")
        .onAppear { practice.start(player) }
        .onDisappear { practice.stop(player) }
    }
    private func name(_ p: PracticePress) -> String {
        switch p { case .previous: "Triple press"; case .next: "Double press"; case .single: "One press"; case .intent: "Your press" }
    }
}
#endif
