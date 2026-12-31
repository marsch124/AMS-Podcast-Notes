import SwiftUI
import PodcastCore
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

// The look: Apple's own controls, text styles and materials; colour lives in the content. Each part of the app has
// ONE colour of its own (`Paint`), a little lighter at night. Red is for a real failure only. No teal.

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum Theme {
    /// Listen (the player) · Notes (the list) · one note · Shows and Queue · the Keep button · Settings · a real failure.
    static let listen = paint(Paint.listen), notes = paint(Paint.notes), note = paint(Paint.note), shows = paint(Paint.shows)
    static let keep = paint(Paint.keep), settings = paint(Paint.settings), alarm = paint(Paint.alarm)
    /// The gold on a coloured or dark page: the Keep button and the marks of the player.
    static let keepBright = Color(hex: "FFC53D")
    static let corner: CGFloat = 12

    /// A colour of the paint box: its day value by day, its night value at night.
    static func paint(_ p: Paint.Pair) -> Color {
        #if canImport(UIKit)
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: p.night)) : UIColor(Color(hex: p.day)) })
        #else
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(Color(hex: p.night)) : NSColor(Color(hex: p.day)) })
        #endif
    }
    /// Words in a colour: brighter at night; by day darkened until they stand out 4.5 to 1 on their own wash.
    /// Grey detail inside a list heading, where the system's own grey is dimmed twice.
    static func quiet(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(white: 0.66) : Color(white: 0.42) }
    static func ink(_ c: Color, _ scheme: ColorScheme) -> Color {
        let r = c.resolve(in: EnvironmentValues())
        let rgb = [Double(r.red), Double(r.green), Double(r.blue)]
        if scheme == .dark {
            // On its own wash over a dark card, 6 to 1.
            let back = light(rgb.map { $0 * 0.28 + 0.11 * 0.72 })
            var t = 0.42
            while t < 0.9, (light(rgb.map { $0 + (1 - $0) * t }) + 0.05) / (back + 0.05) < 6 { t += 0.04 }
            return Color(red: rgb[0] + (1 - rgb[0]) * t, green: rgb[1] + (1 - rgb[1]) * t, blue: rgb[2] + (1 - rgb[2]) * t)
        }
        let page = [0.949, 0.949, 0.969]
        let back = light(zip(rgb, page).map { $0 * 0.12 + $1 * 0.88 })
        var k = 0.90
        while k > 0.3, (back + 0.05) / (light(rgb.map { $0 * k }) + 0.05) < 4.6 { k -= 0.03 }
        return Color(red: rgb[0] * k, green: rgb[1] * k, blue: rgb[2] * k)
    }
    private static func light(_ rgb: [Double]) -> Double {
        let l = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * l[0] + 0.7152 * l[1] + 0.0722 * l[2]
    }
    static func wash(_ c: Color, _ scheme: ColorScheme) -> Color { c.opacity(scheme == .dark ? 0.28 : 0.12) }

    #if os(macOS)
    private static func dayNight(_ day: Double, _ night: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { NSColor(white: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? night : day, alpha: 1) })
    }
    #endif
    static var page: Color {
        #if canImport(UIKit)
        Color(.systemGroupedBackground)
        #else
        // The Mac's own window and card colours are both white by day: a card would not show.
        dayNight(0.955, 0.115)
        #endif
    }
    static var card: Color {
        #if canImport(UIKit)
        Color(.secondarySystemGroupedBackground)
        #else
        dayNight(1, 0.175)
        #endif
    }
}

/// A large symbol in a full-colour rounded square.
struct IconBadge: View {
    var symbol: String
    var colour: Color
    var size: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    var body: some View {
        let s = size * min(scale, 1.5)
        Image(systemName: symbol).font(.system(size: s * 0.52, weight: .semibold)).foregroundStyle(.white)
            .frame(width: s, height: s)
            .background(colour.gradient, in: RoundedRectangle(cornerRadius: s * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The one main button of a page: always in full colour. The Mac turns Apple's own one grey as soon as another window is in front.
struct MainButton: ButtonStyle {
    var colour: Color
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).lineLimit(1).foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 7)
            .background(colour, in: Capsule()).opacity(configuration.isPressed || !enabled ? 0.6 : 1).contentShape(Capsule())
    }
}
extension View {
    /// The Mac's accent colour is the person's own choice (yellow, say, which white words cannot stand on): the app's blue is named.
    /// Never grey: until it is `ready` it is only paler and does not answer.
    @ViewBuilder func mainButton(_ colour: Color? = nil, ready: Bool = true) -> some View {
        let full = colour ?? Theme.listen
        #if os(macOS)
        buttonStyle(MainButton(colour: full.opacity(ready ? 1 : 0.5))).allowsHitTesting(ready).accessibilityHint(ready ? "" : "Not ready yet")
        #else
        buttonStyle(.borderedProminent).tint(full.opacity(ready ? 1 : 0.5)).foregroundStyle(.white).allowsHitTesting(ready).accessibilityHint(ready ? "" : "Not ready yet")
        #endif
    }
}

/// "Remove …": quiet grey-blue, never red (red is for a real failure).
struct RemoveButton: View {
    var text: String
    var action: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View { Button(action: action) { Label(text, systemImage: "trash") }.buttonStyle(.borderless).labelStyle(.titleAndIcon).foregroundStyle(Theme.ink(Theme.settings, scheme)).tint(Theme.ink(Theme.settings, scheme)) }
}

/// A side button: its colour as a light wash, its words deep by day and bright at night. At most about 28 points
/// high, 8 at the sides, only as wide as its words.
struct SoftButton: ButtonStyle {
    var colour: Color
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(TightLabel()).font(.body.weight(.medium)).lineLimit(1)
            .foregroundStyle(Theme.ink(colour, scheme))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Theme.wash(colour, scheme), in: Capsule())
            .opacity(configuration.isPressed || !enabled ? 0.55 : 1)
            // Drawn small, but a finger gets the full 44 points.
            .contentShape(Rectangle().inset(by: -6))
    }
}
private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 5) { configuration.icon; configuration.title } }
}

/// A part's heading: its symbol and name in its own colour.
private struct QuietDetail: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View { content.foregroundStyle(Theme.quiet(scheme)) }
}
extension View {
    /// Grey detail in a list heading that stays readable.
    func quietDetail() -> some View { modifier(QuietDetail()) }
}

struct PartHeading: View {
    var text: String
    var symbol: String
    var colour: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Label(text, systemImage: symbol).font(.headline).foregroundStyle(Theme.ink(colour, scheme))
            .textCase(nil).accessibilityAddTraits(.isHeader)
    }
}

/// Icon, small coloured name, and under it what is typed or chosen: one field of the form.
struct Field<Content: View>: View {
    var name: String
    var symbol: String
    var colour: Color
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme)).accessibilityHidden(true)
                content.textFieldStyle(.plain).labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .tightRow()
    }
}

/// Two things on one line; under each other when the text is so large that they would be cut.
struct Spread<A: View, B: View>: View {
    @ViewBuilder var first: A
    @ViewBuilder var second: B
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { first; Spacer(minLength: 8); second }
            VStack(alignment: .leading, spacing: 6) { first; second }
        }
    }
}

/// Things next to each other, going on in the next line when the line is full.
struct Flow: Layout {
    var spacing: CGFloat = 8
    private func place(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, at: [CGPoint]) {
        var at: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let z = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + z.width > width { x = 0; y += row + spacing; row = 0 }
            at.append(CGPoint(x: x, y: y)); x += z.width + spacing; row = max(row, z.height); widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + row), at)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // The same width as when it was measured: with its own narrow one, a button that grew a hair fell into a row nobody had made room for.
        let width = max(b.width, proposal.width ?? b.width)
        for (s, p) in zip(subviews, place(width, subviews).at) { s.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: ProposedViewSize(width: width, height: nil)) }
    }
}

/// A notice inside the content: something to know or to do, with its button.
struct Notice<Actions: View>: View {
    var symbol: String
    var colour: Color
    var title: String
    var text: String
    var id: String
    @ViewBuilder var actions: Actions
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            IconBadge(symbol: symbol, colour: colour, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                actions
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(Theme.wash(colour, scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}
extension Notice where Actions == EmptyView {
    init(symbol: String, colour: Color, title: String, text: String, id: String) { self.init(symbol: symbol, colour: colour, title: title, text: text, id: id) { EmptyView() } }
}

extension View {
    func tightRow() -> some View { listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)) }
    /// A page that opens on top starts right under its title.
    func tightPage() -> some View { contentMargins(.top, 8, for: .scrollContent) }
    func screenID(_ id: String) -> some View { accessibilityElement(children: .contain).accessibilityIdentifier(id) }
    func inlineTitle() -> some View {
        #if os(iOS)
        return navigationBarTitleDisplayMode(.inline)
        #else
        return self
        #endif
    }
    func numberPad() -> some View {
        #if os(iOS)
        return keyboardType(.numberPad)
        #else
        return self
        #endif
    }
    /// `-look dark` / `-look light` force the look for pictures.
    func testLook() -> some View { modifier(TestLook()) }
    func addressPad() -> some View {
        #if os(iOS)
        return keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        return autocorrectionDisabled()
        #endif
    }
    func macSheet(width: CGFloat = 460, height: CGFloat = 520) -> some View {
        #if os(macOS)
        return frame(minWidth: width, idealWidth: width, minHeight: height, idealHeight: height)
        #else
        return self
        #endif
    }
}

func count(_ n: Int, _ one: String) -> String { "\(n) \(n == 1 ? one : one + "s")" }

enum AppVersion {
    static var text: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }
}

/// The value of a launch argument, written `-open results` (simulators) or `-open:results` (the Mac: a bare word
/// there is taken for a file to open, and no window shows).
enum LaunchArg {
    static func value(_ name: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        if let joined = a.first(where: { $0.hasPrefix(name + ":") }) { return String(joined.dropFirst(name.count + 1)) }
        guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
        return a[i + 1]
    }
    static func has(_ name: String) -> Bool { ProcessInfo.processInfo.arguments.contains(name) }
}

/// `-look dark` / `-look light` force the look for pictures.
struct TestLook: ViewModifier {
    private static let forced: ColorScheme? = {
        let v = LaunchArg.value("-look")
        return v == "dark" ? .dark : v == "light" ? .light : nil
    }()
    func body(content: Content) -> some View { content.preferredColorScheme(TestLook.forced) }
}
