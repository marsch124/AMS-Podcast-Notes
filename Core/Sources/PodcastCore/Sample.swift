import Foundation

/// Invented shows, episodes and notes for pictures and screen tests (`-sample`). Nothing here is real.
public enum Sample {
    public static let morning = Show(title: "The Morning Desk", author: "Halden Audio", feed: "https://feeds.example.com/morning-desk", language: "en", now: day(-40))
    public static let miles = Show(title: "Slow Miles Club", author: "Ines Varga", feed: "https://feeds.example.com/slow-miles", language: "en", now: day(-30))
    public static let kvall = Show(title: "Kvällsbänken", author: "Studio Björkvik", feed: "https://feeds.example.com/kvallsbanken", language: "sv-SE", now: day(-25))
    public static let werkbank = Show(title: "Werkbank am Abend", author: "Radio Lindenhof", feed: "https://feeds.example.com/werkbank", language: "de", downloadsBySelf: false, now: day(-20))
    /// Added long ago and never played: for "Not played for months".
    public static let coast = Show(title: "Letters from the Coast", author: "Marlow Finch", feed: "https://feeds.example.com/coast-letters", language: "en", downloadsBySelf: false, now: day(-150))
    public static let shows: [Show] = [(morning, "News"), (miles, "Training"), (kvall, "Evening"), (werkbank, "Evening"), (coast, "")].map { s, g in
        var s = s; s.group = g; s.tells = s.id == morning.id; if s.id == coast.id { s.playedUpTo = day(-20) }; return s
    }

    /// A fixed "now" so that pictures look the same every time: 30 Dec 2026, 07:30 UTC.
    public static let now = Date(timeIntervalSince1970: 1_798_615_800)
    static func day(_ offset: Double, hour: Double = 6) -> Date { Date(timeIntervalSince1970: 1_798_588_800 + offset * 86_400 + hour * 3600) }

    /// What a feed would list for a show, newest first.
    public static func feedEpisodes(for show: Show) -> [FeedEpisode] {
        func ep(_ n: Int, _ title: String, _ daysAgo: Double, _ minutes: Double, _ about: String) -> FeedEpisode {
            FeedEpisode(showID: show.id, key: "sample-\(show.id)-\(n)", title: title, date: day(-daysAgo), duration: minutes * 60,
                        audio: "https://media.example.com/\(show.id)/\(n).mp3", kind: "audio/mpeg", bytes: Int(minutes * 480_000), about: about)
        }
        switch show.id {
        case morning.id: return [
            ep(48, "Why small routines stick", 1, 42, "A desk, a kettle and ten minutes: why the smallest habits are the ones that last."),
            ep(47, "The two-minute rule, tested", 8, 38, "We tried it for a month. What worked, and what quietly fell away."),
            ep(46, "A calendar with nothing in it", 15, 45, "On leaving room, and why an empty morning is not a wasted one."),
            ep(45, "The list that got shorter", 22, 36, "Four people cut their lists in half. Nobody missed the rest."),
        ]
        case miles.id: return [
            ep(21, "Easy days, honestly easy", 2, 55, "Most of us run the slow runs too fast. A coach explains how slow is slow."),
            ep(20, "What a long ride teaches", 9, 63, "Six hours on a bike and what is left to think about at the end."),
        ]
        case kvall.id: return [
            ep(12, "Att börja om efter femtio", 3, 47, "Tre samtal om att byta spår mitt i livet."),
            ep(11, "Tystnaden i verkstaden", 10, 39, "Om hantverk, tålamod och att lyssna på materialet."),
            ep(10, "Brev som aldrig skickades", 17, 41, "Om det vi skriver för att förstå oss själva."),
            ep(9, "Den långa vägen hem", 24, 44, "En promenad genom fem byar."),
        ]
        case coast.id: return [
            ep(33, "The lighthouse that moved", 12, 29, "A village, a cliff and a very slow crane."),
            ep(32, "Salt on the window", 42, 31, "A winter in a house by the water."),
            ep(31, "What the ferry carries", 73, 27, "Bread, letters and one piano."),
            ep(30, "The last net maker", 104, 33, "A craft with one pupil left."),
        ]
        default: return [
            ep(7, "Warum gutes Werkzeug Zeit spart", 4, 51, "Ein Gespräch über Hobel, Geduld und den Preis billiger Dinge."),
            ep(6, "Ordnung auf kleinem Raum", 11, 44, "Wie eine Werkstatt auf sechs Quadratmetern funktioniert."),
        ]
        }
    }

    /// An episode's text, as a feed writes it. The newest episode of the first show names its chapters by their times.
    public static func text(for e: FeedEpisode?) -> String {
        guard let e else { return "" }
        guard e.key == "sample-\(morning.id)-48" else { return "<p>\(e.about)</p>" }
        return "<p>\(e.about)</p><p>00:00 Hello, and a full kettle<br>05:40 What a routine is for<br>14:20 The worst day test<br>21:05 Two minutes are enough<br>31:30 Planning the restart<br>38:10 Your letters</p><p>Tove Halden’s book: <a href=\"https://www.example.com/quiet-kiln\">The Quiet Kiln</a></p><p>Write to us: <a href=\"mailto:desk@example.com\">desk@example.com</a></p>"
    }

    public static func library() -> Library {
        let m = feedEpisodes(for: morning), s = feedEpisodes(for: miles), k = feedEpisodes(for: kvall), w = feedEpisodes(for: werkbank)
        func mark(_ e: FeedEpisode, at position: Double = 0, played: Bool = false, last: Date? = nil) -> EpisodeMark {
            var x = EpisodeMark(e, now: day(-1)); x.position = position; x.played = played; x.lastPlayedAt = last; return x
        }
        func note(_ n: Int, _ show: Show, _ e: FeedEpisode, at t: Double, pressed: Date, _ state: Note.State = .ready, lang: String, words: String = "", summary: String = "", comment: String = "", own: String = "") -> Note {
            let w = Clip.window(pressedAt: t, before: 30, after: 15, duration: e.duration)
            var made = Note(id: "note_sample\(n)", showID: show.id, showTitle: show.title, episodeKey: e.key, episodeTitle: e.title, episodeDate: e.date,
                        from: w.from, to: w.to, pressedAt: pressed, state: state, language: lang, words: words, summary: summary, comment: comment,
                        ownWords: own, clipFile: state == .waitingForSound ? "" : Note.clipName("note_sample\(n)"), now: pressed)
            if !words.isEmpty {
                // As the iPhone makes them: a file a little longer than the note, and the time of every word.
                made.clipFrom = w.from - Clip.spare; made.clipTo = w.to + Clip.spare
                let list = words.split(whereSeparator: \.isWhitespace).map(String.init), step = (w.to - w.from) / Double(list.count)
                made.wordTimes = TimedWord.pack(list.enumerated().map { TimedWord($1, Clip.spare + Double($0) * step, Clip.spare + Double($0 + 1) * step) })
            }
            return made
        }
        let notes = [
            note(1, morning, m[0], at: 1421, pressed: day(0, hour: 6.4), lang: "en",
                 words: "The routine that sticks is the one you can do on your worst day. That is what Tove Halden writes in her book The Quiet Kiln. If it needs a good mood, it is a project, not a routine.\n\nMake it so small that skipping it feels silly. Two minutes are enough.",
                 summary: "A routine must be small enough for your worst day.", comment: "Try this with the morning stretch.", own: "Start with two minutes, same chair, before coffee."),
            note(2, morning, m[0], at: 2105, pressed: day(0, hour: 6.6), lang: "en",
                 words: "People do not fail at habits, they fail at restarts. Plan the restart: what do you do on the day after you missed one?",
                 summary: "Plan the restart, not only the habit."),
            note(3, miles, s[0], at: 912, pressed: day(-1, hour: 16), .makingWords, lang: "en"),
            note(4, kvall, k[0], at: 1730, pressed: day(-2, hour: 17), .soundOnly("Sound kept. No words could be made from it."), lang: "sv", own: "Det om att våga börja om. Lyssna igen."),
            note(5, werkbank, w[0], at: 640, pressed: day(-3, hour: 18), lang: "de",
                 words: "Ein gutes Werkzeug kauft man einmal. Ein billiges kauft man dreimal und ärgert sich jedes Mal.",
                 summary: "Gutes Werkzeug kauft man nur einmal.", comment: "Für den neuen Hobel merken."),
            note(6, miles, s[1], at: 2890, pressed: day(-6, hour: 9), .failed("The sound bit could not be cut. Tap Try again."), lang: "en"),
            note(7, miles, s[1], at: 1210, pressed: day(-7, hour: 9), lang: "en",
                 words: "Eat before you are hungry and drink before you are thirsty. After four hours on the bike your stomach no longer tells you the truth.",
                 summary: "On a long ride, eat before you are hungry."),
            note(8, morning, m[1], at: 530, pressed: day(-8, hour: 7), lang: "en",
                 words: "If it takes less than two minutes, do it now. The list is for everything else.", summary: "Less than two minutes: do it now."),
        ]
        var lib = Library(shows: shows,
                          episodes: [mark(m[0], at: 1421, last: day(0, hour: 6.6)), mark(m[1], played: true, last: day(-7)), mark(s[0], at: 940, last: day(-1, hour: 16)),
                                     mark(s[1], played: true, last: day(-6, hour: 9)), mark(k[0], at: 1800, last: day(-2, hour: 17)), mark(k[1]), mark(w[0], at: 700, last: day(-3, hour: 18)), mark(w[1])],
                          notes: notes)
        // Two he has not looked at yet, one in the archive, one in the bin.
        for n in notes where ![2, 3].map({ "note_sample\($0)" }).contains(n.id) { var x = n; x.look(now: n.pressedAt.addingTimeInterval(1800)); lib.notes.put(x) }
        lib.archive(["note_sample7"], true, now: day(0, hour: 7)); lib.removeNotes(["note_sample8"], now: day(-4))
        for e in [s[0], k[1], w[1]] { lib.queue.add(e.id, now: day(-1)) }
        lib.settings.changedAt = day(-10); lib.settings.speed = 1.2
        lib.names = Records([NameFix(id: "name_1", heard: "to veh holden", right: "Tove Halden", now: day(-3)), NameFix(id: "name_2", heard: "", right: "Nils Berggren", now: day(-3))])
        return lib
    }

    /// A small invented feed, as a feed's own text (for the parser's test and for trying the fetcher without a network).
    public static let feedText = """
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:podcast="https://podcastindex.org/namespace/1.0">
      <channel>
        <title>The Morning Desk</title>
        <language>en-gb</language>
        <itunes:author>Halden Audio</itunes:author>
        <itunes:image href="https://media.example.com/morning-desk/cover.jpg"/>
        <image><url>https://media.example.com/morning-desk/small.jpg</url><title>Cover</title></image>
        <item>
          <title>The two-minute rule, tested</title>
          <guid isPermaLink="false">morning-47</guid>
          <pubDate>Tue, 22 Dec 2026 06:00:00 +0100</pubDate>
          <itunes:duration>38:05</itunes:duration>
          <description><![CDATA[<p>We tried it for a month.</p> What worked &amp; what fell away.]]></description>
          <podcast:transcript url="https://media.example.com/morning-desk/47.vtt" type="text/vtt"/>
          <enclosure url="https://media.example.com/morning-desk/47.mp3" type="audio/mpeg" length="18280000"/>
        </item>
        <item>
          <title>Why small routines stick</title>
          <guid>morning-48</guid>
          <pubDate>Tue, 29 Dec 2026 06:00:00 +0100</pubDate>
          <itunes:duration>2520</itunes:duration>
          <itunes:image href="https://media.example.com/morning-desk/48.jpg"/>
          <enclosure url="https://media.example.com/morning-desk/48.mp3" type="audio/mpeg" length="20160000"/>
        </item>
        <item>
          <title>A calendar with nothing in it</title>
          <pubDate>15 Dec 2026 06:00:00 GMT</pubDate>
          <itunes:duration>1:02:03</itunes:duration>
          <enclosure url="http://media.example.com/morning-desk/46.mp3" type="audio/mpeg"/>
        </item>
        <item>
          <title>Show notes only, no sound</title>
          <guid>morning-notes</guid>
        </item>
      </channel>
    </rss>
    """
}
