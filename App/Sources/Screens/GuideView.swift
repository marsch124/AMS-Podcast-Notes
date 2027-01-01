import SwiftUI
import PodcastCore

/// "How it works": one group per part with a picture of the real page and a few one-sentence lines, then "Signs in
/// this app". The words are in PodcastCore.
struct GuideView: View {
    @Environment(Store.self) private var store
    @State private var bigger: Guide.Part?
    var body: some View {
        Form {
            ForEach(Guide.parts) { part in
                Section {
                    if part.picture != nil {
                        Button { bigger = part } label: { GuidePicture(part: part, widest: part.id == "mac" ? 420 : 250, says: true) }
                            .buttonStyle(.plain).frame(maxWidth: .infinity).accessibilityLabel("Picture: \(part.title). Opens it bigger").accessibilityIdentifier("guide-picture-\(part.id)")
                    }
                    GuideLines(lines: part.lines)
                } header: { PartHeading(text: part.title, symbol: part.symbol, colour: Theme.paint(part.paint)) }
                .accessibilityIdentifier("guide-part-\(part.id)")
            }
            Section {
                ForEach(Guide.signs) { sign in
                    HStack(spacing: 8) {
                        IconBadge(symbol: sign.symbol, colour: Theme.paint(sign.paint), size: 30)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(sign.name)
                            Text(sign.meaning).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine).accessibilityIdentifier("guide-sign-\(sign.id)")
                }
            } header: { PartHeading(text: "Signs in this app", symbol: "signpost.right.fill", colour: Theme.settings) } footer: { if !store.data.settings.colours.isEmpty { Text("You chose your own colours. The names here are those of the first ones.") } }
        }
        .formStyle(.grouped).navigationTitle("How it works").inlineTitle().screenID("guide-screen")
        .sheet(item: $bigger) { GuideViewer(part: $0).testLook() }
    }
}

struct WhatsNewView: View {
    var body: some View {
        Form {
            ForEach(ChangeLog.entries) { e in
                Section {
                    group("New", e.new, "plus.circle.fill")
                    group("Changed", e.changed, "arrow.left.arrow.right.circle.fill")
                    group("Fixed", e.fixed, "bandage.fill")
                } header: { Text("Version \(e.version), \(e.date)").font(.headline).textCase(nil) }
            }
        }
        .formStyle(.grouped).navigationTitle("What's new").inlineTitle().screenID("whatsnew-screen")
    }
    @ViewBuilder private func group(_ title: String, _ items: [String], _ symbol: String) -> some View {
        if !items.isEmpty {
            PartHeading(text: title, symbol: symbol, colour: Theme.settings)
            ForEach(items, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: - The pictures

/// A numbered circle, on a picture and before its line: black by day, white by night.
struct GuideNumber: View {
    var n: Int
    var size: CGFloat = 18
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        Text("\(n)").font(.system(size: size * 0.62, weight: .bold, design: .rounded)).foregroundStyle(dark ? .black : .white)
            .frame(width: size, height: size).background(dark ? Color.white : Color(white: 0.1), in: Circle())
            .overlay { Circle().stroke(dark ? Color.black.opacity(0.5) : .white, lineWidth: 1.5) }
            .accessibilityHidden(true)
    }
}

/// The picture of a part, with its circles; it follows day and night by itself.
struct GuidePicture: View {
    var part: Guide.Part
    var widest: CGFloat
    /// The small line under it that says what a tap does.
    var says = false
    var body: some View {
        if let name = part.picture, let size = Self.size(name) {
            let scale = min(1, widest / size.width)
            VStack(spacing: 5) {
                Image("guide-" + name).resizable().interpolation(.high).frame(width: size.width * scale, height: size.height * scale)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.secondary.opacity(0.35), lineWidth: 0.5) }
                    .overlay(alignment: .topLeading) {
                        ForEach(part.marks, id: \.n) { m in GuideNumber(n: m.n, size: scale < 0.8 ? 18 : 22).position(x: m.x * scale, y: m.y * scale) }
                    }
                if says {
                    #if os(macOS)
                    Text("Click to see it bigger").font(.caption).foregroundStyle(.secondary)
                    #else
                    Text("Tap to see it bigger").font(.caption).foregroundStyle(.secondary)
                    #endif
                }
            }
            .contentShape(Rectangle())
        }
    }
    static func size(_ name: String) -> CGSize? {
        #if canImport(UIKit)
        UIImage(named: "guide-" + name)?.size
        #else
        NSImage(named: "guide-" + name)?.size
        #endif
    }
}

struct GuideLines: View {
    var lines: [Guide.Line]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    if let n = line.n { GuideNumber(n: n, size: 17) } else { Circle().fill(.tertiary).frame(width: 5, height: 5).frame(width: 17).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 } }
                    Text(line.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// One part of the guide, its picture as large as the page allows.
struct GuideViewer: View {
    var part: Guide.Part
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        GuidePicture(part: part, widest: geo.size.width - 28).frame(maxWidth: .infinity)
                        GuideLines(lines: part.lines)
                    }
                    .padding(14)
                }
            }
            .navigationTitle(part.title).inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.mainButton(Theme.note).keyboardShortcut(.cancelAction).accessibilityIdentifier("guide-bigger-done") } }
        }
        .macSheet(width: part.id == "mac" ? 860 : 460, height: 700)
        .screenID("guide-bigger")
    }
}
