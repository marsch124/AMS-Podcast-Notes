import SwiftUI
import ImageIO
import PodcastCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// Small things several pages share: a show's picture, the small heading of a section, the chip, the marks of an
// episode, the mini player above the tab bar, and the launch arguments that open a page for a picture.

/// A show's picture as a rounded square. Without one (and always with `-sample`: no network): a microphone on the part's colour.
struct Artwork: View {
    var address: String = ""
    var url: URL? = nil
    var seed: String = ""
    var size: CGFloat
    var colour: Color = Theme.listen
    @State private var picture: CGImage?
    var body: some View {
        let u = url ?? URL(string: address)
        Group {
            if let u, !Store.isSample, u.scheme?.lowercased().hasPrefix("http") == true {
                Group { if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill() } else { blank } }
                    .task(id: u) {
                        picture = nil
                        let got = await Pictures.shared.get(u)
                        if !Task.isCancelled { picture = got }
                    }
            } else { blank }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
        .accessibilityHidden(true)
    }
    private var blank: some View {
        ZStack {
            Rectangle().fill((seed.isEmpty ? colour : Cover.colour(seed)).gradient)
            Image(systemName: seed.isEmpty ? "mic.fill" : Cover.symbol(seed)).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
        }
    }
}

/// Show pictures: fetched once, made small (feeds send up to 3000 points), kept in memory, tried again when the net fails.
actor Pictures {
    static let shared = Pictures()
    /// At most about 60 MB; the system empties it when memory is short.
    private let kept = { let c = NSCache<NSURL, CGImage>(); c.totalCostLimit = 60_000_000; return c }()
    private var running: [URL: Task<CGImage?, Never>] = [:]

    func get(_ url: URL) async -> CGImage? {
        if let k = kept.object(forKey: url as NSURL) { return k }
        // The fetch is its own task: a row that scrolls away does not break it off for the others.
        let task = running[url] ?? Task { await Self.fetch(url) }
        running[url] = task
        let image = await task.value
        running[url] = nil
        if let image { kept.setObject(image, forKey: url as NSURL, cost: image.bytesPerRow * image.height) }
        return image
    }
    private static func fetch(_ url: URL) async -> CGImage? {
        for wait in [0.0, 2, 8] {
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            var ask = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 30)
            ask.setValue("image/*", forHTTPHeaderField: "Accept")
            guard let (data, _) = try? await URLSession.shared.data(for: ask),
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else { continue }
            let small: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 720,
                                          kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
            if let image = CGImageSourceCreateThumbnailAtIndex(source, 0, small as CFDictionary) { return image }
        }
        return nil
    }
}

/// The small heading of a section inside a page, in the part's colour.
struct SmallHeading: View {
    var text: String
    var colour: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme)).textCase(nil).accessibilityAddTraits(.isHeader)
    }
}

/// A chip: a small symbol and a few words on a light wash of its colour. The look of `SoftButton`, for menus too.
struct Chip: View {
    var text: String
    var symbol: String
    var colour: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 5) { Image(systemName: symbol); Text(text).monospacedDigit() }
            .font(.body.weight(.medium)).lineLimit(1)
            .foregroundStyle(Theme.ink(colour, scheme))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Theme.wash(colour, scheme), in: Capsule())
            .contentShape(Rectangle().inset(by: -6))
    }
}

/// A small button in full colour (the Keep of the mini player): about 28 points high, only as wide as its words.
struct SmallFullButton: ButtonStyle {
    var colour: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(SmallFullLabel()).font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(.white)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(colour, in: Capsule()).opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle().inset(by: -6))
    }
}
private struct SmallFullLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 4) { configuration.icon; configuration.title } }
}

/// A plain grey line with the red warning mark: something really did not work.
struct ProblemLine: View {
    var text: String
    var id: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm).accessibilityHidden(true)
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline).accessibilityElement(children: .combine).accessibilityIdentifier(id)
    }
}

/// Where an episode's sound is: on this iPhone, on its way (a ring that fills), or not here.
struct DownloadMark: View {
    var state: DownloadState
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        switch state {
        case .here:
            Image(systemName: "arrow.down.circle.fill").foregroundStyle(Theme.ink(Theme.shows, scheme)).accessibilityLabel("On this iPhone")
        case .loading(let part):
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 2.5)
                Circle().trim(from: 0, to: max(0.04, min(1, part))).stroke(Theme.shows, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .frame(width: 15, height: 15).padding(1.5)
            .accessibilityElement().accessibilityLabel("Loading, \(Int((part * 100).rounded())) percent")
        case .none:
            Image(systemName: "arrow.down.circle").foregroundStyle(.tertiary).accessibilityLabel("Not on this iPhone")
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm).accessibilityLabel("Could not be loaded")
        }
    }
}

/// The gold bookmark with a number: so many notes were kept in this episode.
struct KeptCount: View {
    var n: Int
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 2) { Image(systemName: "bookmark.fill"); Text("\(n)").monospacedDigit() }
            .font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink(Theme.keep, scheme))
            .accessibilityElement().accessibilityLabel(count(n, "note") + " kept")
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

/// Launch arguments for pictures, on invented data only (`-sample`). See Docs/SCREENS-FACTS.md.
@MainActor
enum PictureArgs {
    private static var started = false
    /// `-playing`: the invented episode plays (the pause sign shows).
    static func apply(_ player: Player) {
        guard Store.isSample, LaunchArg.has("-playing"), !started else { return }
        started = true
        if player.current != nil, !player.isPlaying { player.toggle() }
    }
    /// `-sheet add | showsettings | words | speed`: the page on top that is open at the start.
    static func sheet(_ name: String) -> Bool { Store.isSample && LaunchArg.value("-sheet") == name }
}

extension View {
    /// iPhone and iPad lists: less air between the groups.
    func compactSections() -> some View {
        #if os(iOS)
        return listSectionSpacing(.compact)
        #else
        return self
        #endif
    }
    /// The mini player above the tab bar, while something is loaded in the player. iPhone and iPad only.
    @ViewBuilder func miniPlayer() -> some View {
        #if os(iOS)
        modifier(WideMiniPlayer())
        #else
        self
        #endif
    }
}

#if os(iOS)
/// iPhone: the glass above the tab bar holds the small player. iPad keeps the bar at the foot.
private struct WideMiniPlayer: ViewModifier {
    @Environment(\.horizontalSizeClass) private var width
    func body(content: Content) -> some View {
        if width == .compact { content } else { content.safeAreaInset(edge: .bottom, spacing: 0) { MiniPlayerBar() } }
    }
}
#endif

/// What is playing, on Notes, Shows and Queue: the title (a tap opens Listen), play or pause, and a small gold Keep.
struct MiniPlayerBar: View {
    @Environment(Player.self) private var player
    @Environment(Desk.self) private var desk
    @Environment(\.colorScheme) private var scheme
    @State private var said: String?
    @State private var round = 0

    var body: some View {
        if let now = player.current {
            HStack(spacing: 8) {
                Button { desk.part = .listen } label: {
                    HStack(spacing: 8) {
                        Artwork(url: now.artwork, size: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(now.episode.title).font(.subheadline.weight(.medium)).lineLimit(1)
                            if let said {
                                Label(said, systemImage: "bookmark.fill").labelStyle(.titleAndIcon).font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.ink(Theme.keep, scheme)).lineLimit(1).accessibilityIdentifier("mini-kept")
                            } else {
                                Text(now.show.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Open the player: \(now.episode.title)").accessibilityIdentifier("mini-open")
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 36, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.ink(Theme.listen, scheme))
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play").accessibilityIdentifier("mini-play")
                Button {
                    player.keep(from: .button)
                    if let m = player.lastKeepMessage { flash(m) }
                } label: { Label("Keep", systemImage: "bookmark.fill") }
                    .buttonStyle(SmallFullButton(colour: Theme.keep)).fixedSize().accessibilityIdentifier("mini-keep")
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
            .accessibilityElement(children: .contain).accessibilityIdentifier("mini-player")
            .onAppear { PictureArgs.apply(player) }
            .onChange(of: player.lastKeepMessage) { _, new in if let new { flash(new) } }
        }
    }
    private func flash(_ text: String) {
        said = text; round += 1
        let mine = round
        Task { try? await Task.sleep(for: .seconds(4)); if mine == round { said = nil } }
    }
}
