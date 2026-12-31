import SwiftUI
import PodcastCore

/// The time line of the player: white up to where he is, a small gold mark where a note was kept, and under it
/// "23:41 · 2 notes kept · −34:05". Drag anywhere on it to move in the episode.
struct TimeLine: View {
    var position: Double
    var duration: Double
    var marks: [Double]
    var seek: (Double) -> Void
    @GestureState private var dragged: Double?
    /// Which way the finger went, decided once in the first 10 points; nil before that.
    @State private var sideways: Bool?

    private func way(_ g: DragGesture.Value) -> Bool? {
        max(abs(g.translation.width), abs(g.translation.height)) < 10 ? nil : abs(g.translation.width) >= abs(g.translation.height)
    }
    /// Where the finger is in the episode; nil for a pull downwards, which closes the page and must not move the place.
    private func place(_ g: DragGesture.Value, _ w: CGFloat) -> Double? {
        guard duration > 0, (g.translation == .zero ? nil : sideways) ?? way(g) ?? true else { return nil }
        return min(1, max(0, g.location.x / w)) * duration
    }

    var body: some View {
        let at = dragged ?? position
        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let part = duration > 0 ? min(1, max(0, at / duration)) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.3)).frame(height: 6)
                    Capsule().fill(.white).frame(width: w * part, height: 6)
                    if duration > 0 {
                        ForEach(Array(marks.enumerated()), id: \.offset) { _, t in
                            RoundedRectangle(cornerRadius: 1.5).fill(Theme.keepBright).frame(width: 3, height: 14)
                                .offset(x: (w - 3) * min(1, max(0, t / duration)))
                        }
                    }
                    Circle().fill(.white).frame(width: 12, height: 12).offset(x: (w - 12) * part)
                }
                .frame(width: w, height: 26).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($dragged) { g, at, _ in at = place(g, w) }
                    .onChanged { g in if g.translation == .zero { sideways = nil } else if sideways == nil { sideways = way(g) } }
                    .onEnded { g in if let d = place(g, w) { seek(d) }; sideways = nil })
            }
            .frame(height: 26)
            .accessibilityElement().accessibilityLabel("Place in the episode")
            .accessibilityValue(TimeText.text(at) + (duration > 0 ? " of " + TimeText.text(duration) : ""))
            .accessibilityAdjustableAction { way in seek(position + (way == .increment ? 30 : -15)) }
            .accessibilityIdentifier("listen-timeline")
            HStack(spacing: 6) {
                Text(TimeText.text(at)).accessibilityIdentifier("listen-time")
                Spacer(minLength: 0)
                if !marks.isEmpty {
                    Label(ListenText.kept(marks.count), systemImage: "bookmark.fill").labelStyle(.titleAndIcon)
                        .foregroundStyle(Theme.keepBright).accessibilityIdentifier("listen-kept-count")
                    Spacer(minLength: 0)
                }
                Text(ListenText.remaining(position: at, duration: duration)).accessibilityIdentifier("listen-left")
            }
            .font(.footnote).monospacedDigit().foregroundStyle(.white.opacity(0.75)).lineLimit(1)
        }
    }
}

/// The speed, 0.8 to 2.5: one tap on a usual speed, or a tenth slower or faster.
struct SpeedPicker: View {
    @Environment(Player.self) private var player
    private let usual: [Double] = [0.8, 1, 1.2, 1.5, 1.8, 2, 2.5]
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button { player.setSpeed(player.speed - 0.1) } label: { Label("Slower", systemImage: "tortoise.fill") }
                    .buttonStyle(SoftButton(colour: Theme.shows)).disabled(player.speed <= AppSettings.speeds.lowerBound).accessibilityIdentifier("speed-slower")
                Text("Speed " + ListenText.speed(player.speed)).font(.headline).monospacedDigit().frame(minWidth: 84).accessibilityIdentifier("speed-now")
                Button { player.setSpeed(player.speed + 0.1) } label: { Label("Faster", systemImage: "hare.fill") }
                    .buttonStyle(SoftButton(colour: Theme.shows)).disabled(player.speed >= AppSettings.speeds.upperBound).accessibilityIdentifier("speed-faster")
            }
            HStack(spacing: 5) {
                ForEach(usual, id: \.self) { s in
                    let chosen = abs(player.speed - s) < 0.05
                    Button { player.setSpeed(s) } label: { Text(ListenText.speed(s)).monospacedDigit().frame(minWidth: 22) }
                        .buttonStyle(SpeedChoice(chosen: chosen))
                        .accessibilityAddTraits(chosen ? .isSelected : []).accessibilityIdentifier("speed-\(ListenText.speed(s))")
                }
            }
        }
        .foregroundStyle(.white).padding(10).fixedSize()
        .accessibilityElement(children: .contain).accessibilityIdentifier("speed-picker")
    }
}
/// One of the usual speeds: the chosen one in full indigo, the others as a light wash.
private struct SpeedChoice: ButtonStyle {
    var chosen: Bool
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.medium)).lineLimit(1)
            .foregroundStyle(chosen ? Color.white : Theme.ink(Theme.shows, scheme))
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(chosen ? Theme.shows : Theme.wash(Theme.shows, scheme), in: Capsule())
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}
