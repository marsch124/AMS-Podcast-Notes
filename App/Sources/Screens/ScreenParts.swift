import SwiftUI
import ImageIO
import PodcastCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// Small things several pages share: a show's picture, the small heading of a section, the chip, the marks of an
// episode, and the launch arguments that open a page for a picture.

/// A show's picture as a rounded square. Without one (and always with `-sample`: no network): a microphone on the part's colour.
struct Artwork: View {
    var address: String = ""
    var url: URL? = nil
    /// The show's name, for the invented covers of `-sample`.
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
    /// Pictures with invented data show an invented cover.
    private var invented: Bool { Store.isSample && !seed.isEmpty }
    private var blank: some View {
        ZStack {
            Rectangle().fill((invented ? Cover.colour(seed) : colour).gradient)
            Image(systemName: invented ? Cover.symbol(seed) : "mic.fill").font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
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
    /// The colour the player takes from this picture; nil while there is no picture.
    func tone(_ url: URL) async -> CoverTone.RGB? {
        guard let image = await get(url) else { return nil }
        let side = 40
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? CoverTone.pick(bytes) : nil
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

/// A plain grey line with the red warning mark: something really did not work.
struct ProblemLine: View {
    var text: String
    var id: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.alarm).accessibilityHidden(true)
            Text(text).foregroundStyle(.secondary).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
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

/// How far he has listened: a short bar under an episode he has started.
struct HeardBar: View {
    var part: Double
    var body: some View {
        Capsule().fill(.quaternary).frame(maxWidth: 160).frame(height: 4)
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Theme.shows).frame(width: max(4, g.size.width * min(1, max(0, part)))) } }
            .padding(.vertical, 2)
            .accessibilityElement().accessibilityLabel("Heard \(Int((part * 100).rounded())) percent").accessibilityIdentifier("heard-bar")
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

/// One thing to do: its symbol over its word, all tiles of a row of the same width.
struct TileLabel: View {
    var word: String, symbol: String, colour: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(spacing: 2) { Image(systemName: symbol).font(.title3).frame(minHeight: 24); Text(word).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7) }
            .foregroundStyle(Theme.ink(colour, scheme)).frame(maxWidth: 120, minHeight: 50)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The green dot of a note he has not looked at yet.
struct NewDot: View {
    var body: some View { Circle().fill(Theme.notes).frame(width: 9, height: 9).accessibilityLabel("Not looked at yet") }
}

/// Hands a text to PARAGON; says so when PARAGON is not on this device.
@MainActor func sendToParagon(_ text: String, with openURL: OpenURLAction, store: Store) {
    guard let url = URL(string: Paragon.captureLink(text)) else { store.say("PARAGON is not on this device"); return }
    openURL(url) { opened in if !opened { store.say("PARAGON is not on this device") } }
}

/// Which topics a note has, worked out once per change of the note.
@MainActor enum TopicBook {
    private static var known: [String: (at: Date, topics: [Topic])] = [:]
    /// Finds the topics of all notes that have none yet, off the screen's thread.
    static func fill(_ notes: [Note]) async {
        let open = notes.filter { known[$0.id]?.at != $0.changedAt }
        guard !open.isEmpty else { return }
        let found = await Task.detached(priority: .utility) { open.map { ($0.id, $0.changedAt, Topics.of($0)) } }.value
        for (id, at, t) in found { known[id] = (at, t) }
    }
    static func of(_ n: Note) -> [Topic] {
        if let k = known[n.id], k.at == n.changedAt { return k.topics }
        let t = Topics.of(n); known[n.id] = (n.changedAt, t)
        return t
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

/// Launch arguments for pictures, on invented data only (`-sample`)..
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
}

/// Invented covers for the sample shows, each with a colour of its own.
enum Cover {
    private static let all: [(String, Color, String)] = [("Morning", Color(hex: "C27A1A"), "sun.horizon.fill"), ("Miles", Color(hex: "2F62C9"), "figure.run"),
                                                         ("Kväll", Color(hex: "6A45B8"), "moon.stars.fill"), ("Werk", Color(hex: "3C7A3A"), "hammer.fill")]
    static func colour(_ title: String) -> Color { all.first { title.contains($0.0) }?.1 ?? Color(hex: "4B4FBF") }
    static func symbol(_ title: String) -> String { all.first { title.contains($0.0) }?.2 ?? "mic.fill" }
}
extension Color { init(_ c: CoverTone.RGB) { self.init(red: c.r, green: c.g, blue: c.b) } }
