import SwiftUI
import NaturalLanguage
import PodcastCore

/// The kept words, in paragraphs. While the bit plays, the word being said is lit; a tap on a word plays from there;
/// names of people and books are bold and in the note's colour.
struct SpokenWords: View {
    var note: Note
    @Environment(Store.self) private var store
    @Environment(Clips.self) private var clips
    @State private var names: [String] = []

    var body: some View {
        let words = note.timedWords, playing = clips.isPlaying(note) && !clips.isPlayingComment
        TimelineView(.animation(minimumInterval: 0.1, paused: !playing || words == nil || Engine.isQuiet)) { _ in
            let lit = playing ? words.flatMap { w in clips.time.flatMap { TimedWord.index(at: $0, in: w) } } : nil
            WordsText(text: note.shownWords, taps: words != nil && !note.clipFile.isEmpty, names: names, lit: lit).equatable()
        }
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == WordsText.scheme, let i = Int(url.host() ?? ""), let words, words.indices.contains(i) else { return .systemAction }
            clips.play(note, at: words[i].start)
            return .handled
        })
        .task(id: note.shownWords + "|\(store.data.liveNames.count)") {
            let text = note.shownWords, language = note.language, taught = store.data.liveNames.map(\.right)
            names = await Task.detached(priority: .userInitiated) { NameFinder.names(in: text, language: language) }.value + taught
        }
    }
}

private struct WordsText: View, Equatable {
    nonisolated static let scheme = "podcastword"
    var text: String
    var taps: Bool
    var names: [String]
    var lit: Int?
    @Environment(\.colorScheme) private var scheme

    nonisolated static func == (a: WordsText, b: WordsText) -> Bool { a.text == b.text && a.taps == b.taps && a.names == b.names && a.lit == b.lit }

    var body: some View {
        Text(styled).lineSpacing(2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("note-words-text")
    }
    private var styled: AttributedString {
        let paragraphs = text.components(separatedBy: "\n").map { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
        let marked = Names.marks(paragraphs.flatMap { $0 }, names: names)
        var out = AttributedString(), i = 0
        for (p, words) in paragraphs.enumerated() {
            if p > 0 { out += AttributedString("\n") }
            for (k, word) in words.enumerated() {
                if k > 0 { out += AttributedString(" ") }
                var w = AttributedString(word)
                w.foregroundColor = marked.contains(i) ? Theme.ink(Theme.note, scheme) : .primary
                if marked.contains(i) { w.inlinePresentationIntent = .stronglyEmphasized }
                if taps { w.link = URL(string: "\(WordsText.scheme)://\(i)") }
                if i == lit { w.backgroundColor = Theme.listen.opacity(scheme == .dark ? 0.55 : 0.28) }
                out += w
                i += 1
            }
        }
        return out
    }
}

/// Names of people (Apple's name finder, on the device; for a language it does not know, by capital letters) and titles of books.
enum NameFinder {
    nonisolated static func names(in text: String, language: String) -> [String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init), code = WordsLanguage.code(language)
        let books = Names.books(words)
        guard code.isEmpty || NLTagger.availableTagSchemes(for: .word, language: NLLanguage(code)).contains(.nameType) else { return books + Names.byCapitals(words) }
        var out = books
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        if !code.isEmpty { tagger.setLanguage(NLLanguage(code), range: text.startIndex..<text.endIndex) }
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            if tag == .personalName { out.append(String(text[range])) }
            return true
        }
        return out
    }
}
