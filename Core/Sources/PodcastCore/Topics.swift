import Foundation

// Topics, found by themselves (since 0.5): by words that belong to a topic, in English, German and Swedish. Nothing is
// stored and nothing is sent away: the topics come from the note's own words each time, so a better list helps old notes too.

public enum Topic: String, CaseIterable, Sendable, Identifiable {
    case training, health, food, mind, tech, work, money, culture, world
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .training: "Training"; case .health: "Health"; case .food: "Food"; case .mind: "Mind and habits"; case .tech: "Tech"
        case .work: "Work"; case .money: "Money"; case .culture: "Books and culture"; case .world: "World and nature"
        }
    }
    public var symbol: String {
        switch self {
        case .training: "figure.run"; case .health: "heart"; case .food: "fork.knife"; case .mind: "brain"; case .tech: "desktopcomputer"
        case .work: "hammer"; case .money: "creditcard"; case .culture: "book"; case .world: "globe.europe.africa"
        }
    }
}

public enum Topics {
    /// Beginnings of words, in small letters without accents. "=" in front: only the whole word.
    private static let stems: [Topic: [String]] = [
        .training: ["train", "=run", "=runs", "runn", "marathon", "triathl", "cycling", "cyclist", "=bike", "=bikes", "swim", "workout", "interval", "=pace", "zone 2", "heart rate", "=vo2", "threshold", "strength", "endurance", "race", "coach", "athlet", "recovery", "=sets", "=reps", "stretch", "muscle",
                    "laufen", "laufer", "radfahr", "schwimm", "ausdauer", "kraft", "wettkampf", "puls", "muskel", "traning", "trana", "tranar", "lopning", "lopare", "springa", "cykl", "simma", "simning", "styrka", "uthallighet", "tavling", "aterhamtning"],
        .health: ["health", "sleep", "doctor", "disease", "blood", "=heart", "pain", "injur", "medicin", "hospital", "therapy", "cancer", "hormone", "=ageing", "=aging", "longevity", "illness", "immune", "vaccin", "cholesterol", "diabet", "breathing",
                  "gesund", "schlaf", "arzt", "krank", "schmerz", "=blut", "=herz", "alter", "halsa", "somn", "sova", "lakare", "sjuk", "smarta", "=blod", "hjarta", "=ont", "aldra"],
        .food: ["food", "=eat", "=eating", "diet", "protein", "recipe", "cook", "kitchen", "vegetable", "=meal", "=meals", "sugar", "coffee", "bread", "nutrition", "carbohydrat", "restaurant", "=salt", "breakfast", "=wine",
                "essen", "ernahr", "rezept", "kochen", "kuche", "gemuse", "zucker", "kaffee", "brot", "fruhstuck", "=mat", "maten", "recept", "laga mat", "kok", "gronsak", "socker", "kaffe", "brod", "frukost"],
        .mind: ["habit", "routine", "mindset", "meditat", "motivat", "stress", "anxiety", "emotion", "feeling", "happiness", "attention", "focus", "discipline", "psycholog", "willpower", "patience", "gratitude", "procrastinat", "mood", "restart",
                "gewohnheit", "achtsam", "gefuhl", "gluck", "aufmerksam", "geduld", "angst", "vana", "vanor", "kansla", "kanslor", "lycka", "tanke", "tankar", "talamod", "oro", "borja om"],
        .tech: ["computer", "software", "=app", "=apps", "iphone", "=mac", "=macs", "macbook", "apple", "google", "microsoft", "internet", "=ai", "artificial intelligence", "algorithm", "programm", "=code", "coding", "robot", "chip", "=data", "battery", "automation", "shortcut", "keyboard", "browser", "password", "=ki", "digital", "technolog",
                "rechner", "kunstliche intelligenz", "dator", "programvara", "teknik", "losenord", "batteri", "artificiell"],
        .work: ["=work", "=job", "=jobs", "career", "company", "companies", "meeting", "manager", "leader", "business", "customer", "project", "team", "craft", "workshop", "=tool", "=tools", "startup", "productiv", "colleague", "deadline",
                "arbeit", "beruf", "firma", "kunde", "werkzeug", "werkstatt", "handwerk", "besprechung", "=jobb", "arbete", "foretag", "=mote", "=moten", "=chef", "hantverk", "verktyg", "verkstad", "yrke"],
        .money: ["money", "invest", "stock market", "=fund", "=funds", "pension", "savings", "interest rate", "inflation", "econom", "=tax", "=taxes", "mortgage", "=bank", "=banks", "price", "budget", "retire",
                 "geld", "aktie", "zinsen", "steuer", "wirtschaft", "preis", "rente", "pengar", "aktier", "=ranta", "rantan", "skatt", "ekonomi", "=pris", "priset"],
        .culture: ["book", "novel", "author", "film", "movie", "music", "=song", "=songs", "=art", "artist", "painting", "theatre", "theater", "poem", "poet", "histor", "museum", "photograph", "=reading", "language",
                   "buch", "bucher", "roman", "schriftsteller", "musik", "kunst", "geschichte", "gedicht", "=bok", "=boken", "bocker", "forfattar", "konst", "historia", "sprak", "litteratur"],
        .world: ["climate", "nature", "forest", "animal", "ocean", "planet", "politic", "election", "government", "=war", "democra", "energy", "travel", "society", "science", "universe", "=space", "weather", "garden",
                 "klima", "natur", "=wald", "tiere", "politik", "wahl", "regierung", "=krieg", "energie", "reise", "gesellschaft", "wissenschaft", "=skog", "skogen", "djur", "=havet", "regering", "=krig", "resa", "samhalle", "vetenskap", "rymden", "tradgard"],
    ]
    /// At most two, the strongest first. A topic needs two different words, or one in the title, the one line or the names of episode and show.
    public static func of(_ n: Note) -> [Topic] {
        find(strong: [n.title, n.shownSummary, n.episodeTitle, n.showTitle], weak: [n.shownWords, n.comment, n.ownWords])
    }
    private struct Stem { let text: String; let topic: Topic; let whole: Bool }
    private static let all: [Stem] = stems.flatMap { topic, list in list.map { Stem(text: $0.hasPrefix("=") ? String($0.dropFirst()) : $0, topic: topic, whole: $0.hasPrefix("=")) } }
    /// One-word beginnings by their text, so that a long list costs nothing per note.
    private static let single = Dictionary(grouping: all.filter { !$0.text.contains(" ") }, by: \.text)
    private static let phrases = all.filter { $0.text.contains(" ") }
    private static let longest = all.map(\.text.count).max() ?? 0

    static func find(strong: [String], weak: [String]) -> [Topic] {
        /// What belongs to which topic in these texts: each beginning counts once.
        func hits(_ texts: [String]) -> [Topic: Set<String>] {
            let words = NoteSearch.plain(texts.joined(separator: " . ")).split { !$0.isLetter && !$0.isNumber }
            var out: [Topic: Set<String>] = [:]
            for w in Set(words) where w.count > 1 {
                for n in 2...min(longest, max(2, w.count)) {
                    for s in single[String(w.prefix(n))] ?? [] where !s.whole || n == w.count { out[s.topic, default: []].insert(s.text) }
                }
            }
            let line = " " + words.joined(separator: " ")
            for p in phrases where line.contains(" " + p.text) { out[p.topic, default: []].insert(p.text) }
            return out
        }
        let s = hits(strong), w = hits(weak)
        return Topic.allCases.enumerated().map { i, topic in
            (i, topic, (s[topic]?.count ?? 0) * 2 + (w[topic] ?? []).subtracting(s[topic] ?? []).count)
        }.filter { $0.2 >= 2 }.sorted { ($0.2, $1.0) > ($1.2, $0.0) }.prefix(2).map(\.1)
    }
}
