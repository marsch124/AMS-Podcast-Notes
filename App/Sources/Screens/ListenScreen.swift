import SwiftUI
import PodcastCore

/// Listen: the player. The picture, the title, the time line with a gold mark for every kept note, back 15 /
/// play / ahead 30, the ONE main button (gold: Keep), and three small chips: speed, sleep, queue.
struct ListenScreen: View {
    @Environment(Store.self) private var store
    @Environment(Desk.self) private var desk
    @Environment(Player.self) private var player
    @Environment(\.colorScheme) private var scheme
    /// The short line after a press ("Kept"), shown for a few seconds. `-kept` keeps it up for a picture.
    @State private var said: String? = Store.isSample && LaunchArg.has("-kept") ? "Kept" : nil
    @State private var round = 0
    @State private var showsSpeed = PictureArgs.sheet("speed")

    var body: some View {
        NavigationStack {
            Group {
                if let now = player.current { playing(now) } else { nothing }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.page)
            .navigationTitle("Listen").inlineTitle()
        }
        .screenID("listen-screen")
        .onAppear { PictureArgs.apply(player) }
        .onChange(of: player.lastKeepMessage) { _, new in if let new { flash(new) } }
    }

    // MARK: Something is loaded

    /// The largest picture that leaves everything on the screen; with very large text the page scrolls.
    private func playing(_ now: PlayingEpisode) -> some View {
        ViewThatFits(in: .vertical) {
            page(now, picture: 240)
            page(now, picture: 170)
            page(now, picture: 110)
            ScrollView { page(now, picture: 110) }
        }
    }

    private func page(_ now: PlayingEpisode, picture: CGFloat) -> some View {
        VStack(spacing: 8) {
            StorageBanner()
            Artwork(url: now.artwork, size: picture).padding(.top, 6)
            VStack(spacing: 1) {
                Text(now.episode.title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("listen-title")
                Text(detail(now)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).accessibilityIdentifier("listen-show")
            }
            TimeLine(position: player.position, duration: player.duration, marks: player.notesKeptInCurrent) { player.seek(to: $0) }
            controls
            Button {
                player.keep(from: .button)
                if let m = player.lastKeepMessage { flash(m) }
            } label: {
                Label(ListenText.keepButton(secondsBefore: store.data.settings.secondsBefore), systemImage: "bookmark.fill").frame(maxWidth: .infinity)
            }
            .mainButton(Theme.keep).controlSize(.large).accessibilityIdentifier("listen-keep")
            Group {
                if player.isListeningForComment {
                    Label("Kept. Say your comment, or wait", systemImage: "bookmark.fill").labelStyle(.titleAndIcon).fontWeight(.semibold)
                        .foregroundStyle(Theme.ink(Theme.keep, scheme)).accessibilityIdentifier("listen-comment")
                } else if let said {
                    Label(said, systemImage: "bookmark.fill").labelStyle(.titleAndIcon).fontWeight(.semibold)
                        .foregroundStyle(Theme.ink(Theme.keep, scheme)).accessibilityIdentifier("listen-kept")
                } else {
                    Text("or triple press on the AirPods").foregroundStyle(.secondary).accessibilityIdentifier("listen-keep-hint")
                }
            }
            .font(.footnote).lineLimit(1)
            chips
            if let problem = player.problem { ProblemLine(text: problem, id: "listen-problem") }
        }
        .padding(.horizontal, 14).padding(.bottom, 8)
        .frame(maxWidth: 460)
    }

    private func detail(_ now: PlayingEpisode) -> String {
        [now.show.title, now.episode.date.map { DayText.brief($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var controls: some View {
        HStack(spacing: 34) {
            Button { player.jump(by: -15) } label: { Image(systemName: "gobackward.15").font(.title).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel("Back 15 seconds").accessibilityIdentifier("listen-back")
            Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 58)).contentShape(Circle()) }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play").accessibilityIdentifier("listen-play")
            Button { player.jump(by: 30) } label: { Image(systemName: "goforward.30").font(.title).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel("Ahead 30 seconds").accessibilityIdentifier("listen-ahead")
        }
        .buttonStyle(.plain).foregroundStyle(Theme.listen)
    }

    // MARK: The chips

    private var chips: some View {
        Flow(spacing: 6) {
            Button { showsSpeed = true } label: { Chip(text: "Speed " + ListenText.speed(player.speed), symbol: "speedometer", colour: Theme.shows) }
                .buttonStyle(.plain).accessibilityIdentifier("listen-speed")
                .popover(isPresented: $showsSpeed) { SpeedPicker().presentationCompactAdaptation(.popover).presentationBackground(Theme.card).testLook() }
            Menu {
                Button("Off") { player.setSleep(minutes: nil) }.accessibilityIdentifier("sleep-off")
                ForEach([15, 30, 45, 60], id: \.self) { m in
                    Button("\(m) min") { player.setSleep(minutes: m) }.accessibilityIdentifier("sleep-\(m)")
                }
                Button("End of episode") { player.setSleepAtEndOfEpisode() }.accessibilityIdentifier("sleep-end")
            } label: {
                TimelineView(.periodic(from: .now, by: 20)) { time in
                    Chip(text: player.sleepsAtEndOfEpisode ? "Sleep at the end" : ListenText.sleep(endsAt: player.sleepEndsAt, now: time.date), symbol: "moon.fill", colour: Theme.shows)
                }
            }
            .buttonStyle(.plain).accessibilityIdentifier("listen-sleep")
            Button { desk.part = .queue } label: { Chip(text: "Queue \(store.data.queued.count)", symbol: "list.bullet", colour: Theme.shows) }
                .buttonStyle(.plain).accessibilityIdentifier("listen-queue")
        }
        .padding(.top, 2)
    }

    // MARK: Nothing is loaded

    private var nothing: some View {
        VStack(spacing: 8) {
            StorageBanner()
            Spacer(minLength: 8)
            IconBadge(symbol: "play.fill", colour: Theme.listen, size: 52)
            Text("Nothing is playing").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("Choose an episode from your shows.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button { desk.part = .shows } label: { Label("Choose an episode", systemImage: Part.shows.symbol) }
                .mainButton(Theme.listen).accessibilityIdentifier("listen-choose")
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 14)
        .accessibilityElement(children: .contain).accessibilityIdentifier("listen-empty")
    }

    private func flash(_ text: String) {
        said = text; round += 1
        let mine = round
        Task { try? await Task.sleep(for: .seconds(4)); if mine == round { said = nil } }
    }
}

/// The thin time line: blue up to where he is, a small gold mark where a note was kept, and under it
/// "23:41 · 2 notes kept · −34:05". Drag anywhere on it to move in the episode.
struct TimeLine: View {
    var position: Double
    var duration: Double
    var marks: [Double]
    var onColour = false
    var seek: (Double) -> Void
    @State private var dragged: Double?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let at = dragged ?? position
        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let part = duration > 0 ? min(1, max(0, at / duration)) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(onColour ? AnyShapeStyle(.white.opacity(0.3)) : AnyShapeStyle(.quaternary)).frame(height: onColour ? 6 : 4)
                    Capsule().fill(onColour ? .white : Theme.listen).frame(width: w * part, height: onColour ? 6 : 4)
                    if duration > 0 {
                        ForEach(Array(marks.enumerated()), id: \.offset) { _, t in
                            RoundedRectangle(cornerRadius: 1.5).fill(onColour ? Color.yellow : Theme.keep).frame(width: 3, height: onColour ? 14 : 12)
                                .offset(x: (w - 3) * min(1, max(0, t / duration)))
                        }
                    }
                    Circle().fill(onColour ? .white : Theme.listen).frame(width: 12, height: 12).offset(x: (w - 12) * part)
                }
                .frame(width: w, height: 26).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { g in if duration > 0 { dragged = min(1, max(0, g.location.x / w)) * duration } }
                    .onEnded { _ in if let d = dragged { seek(d) }; dragged = nil })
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
                        .foregroundStyle(Theme.ink(Theme.keep, scheme)).accessibilityIdentifier("listen-kept-count")
                    Spacer(minLength: 0)
                }
                Text(ListenText.remaining(position: at, duration: duration)).accessibilityIdentifier("listen-left")
            }
            .font(.footnote).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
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
        .padding(10).fixedSize()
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
