import Foundation

// His own colours for the parts, and the calm look after dark (0.8).

/// A part of the app whose colour he can choose. Keep stays gold and a failure red: those two colours mean something.
public enum PaintPart: String, CaseIterable, Sendable, Identifiable {
    case listen, notes, note, shows, settings
    public var id: String { rawValue }
    public var title: String { switch self { case .listen: "Player"; case .notes: "Notes"; case .note: "One note"; case .shows: "Shows and queue"; case .settings: "Settings" } }
    public var standard: PaintName { switch self { case .listen: .blue; case .notes: .green; case .note: .violet; case .shows: .indigo; case .settings: .slate } }
}
/// The colours there are to choose from. No teal, no red, no gold.
public enum PaintName: String, CaseIterable, Sendable, Identifiable {
    case blue, indigo, violet, plum, green, olive, copper, slate
    public var id: String { rawValue }
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    public var pair: Paint.Pair {
        switch self {
        case .blue: Paint.listen; case .indigo: Paint.shows; case .violet: Paint.note; case .green: Paint.notes; case .slate: Paint.settings
        case .plum: Paint.Pair(day: "8E3F7F", night: "C272B3"); case .olive: Paint.Pair(day: "66701F", night: "9DA84A"); case .copper: Paint.Pair(day: "9A5419", night: "CF8446")
        }
    }
}
public enum PaintChoice {
    /// What he chose, as the settings keep it: part → colour. Anything unknown, or a colour two parts would share, falls back.
    public static func all(_ stored: [String: String]) -> [PaintPart: PaintName] {
        var out: [PaintPart: PaintName] = [:], used = Set<PaintName>()
        for p in PaintPart.allCases { if let n = stored[p.rawValue].flatMap(PaintName.init), used.insert(n).inserted { out[p] = n } }
        for p in PaintPart.allCases where out[p] == nil {
            let n = used.contains(p.standard) ? PaintName.allCases.first { !used.contains($0) }! : p.standard
            out[p] = n; used.insert(n)
        }
        return out
    }
    /// Each part keeps a colour of its own: the part that had this colour gets the old one of the other.
    public static func choosing(_ name: PaintName, for part: PaintPart, in stored: [String: String]) -> [String: String] {
        var now = all(stored)
        if let other = now.first(where: { $0.value == name })?.key, other != part { now[other] = now[part] }
        now[part] = name
        return now.allSatisfy { $0.value == $0.key.standard } ? [:] : Dictionary(uniqueKeysWithValues: now.map { ($0.key.rawValue, $0.value.rawValue) })
    }
}

public enum Evening {
    public static let choices = [18, 19, 20, 21, 22]
    public static let ends = 6
    public static func isOn(_ on: Bool, from hour: Int, now: Date, calendar: Calendar = .current) -> Bool {
        let h = calendar.component(.hour, from: now)
        return on && (h >= hour || h < ends)
    }
    public static func calm(_ p: Paint.Pair) -> Paint.Pair { Paint.Pair(day: p.day, night: calm(p.night)) }
    /// Softer and warmer: a third of the way to a warm grey.
    public static func calm(_ hex: String) -> String {
        let to = [0x9A, 0x8C, 0x7A], v = Int(hex, radix: 16) ?? 0
        let c = [(v >> 16) & 255, (v >> 8) & 255, v & 255]
        return zip(c, to).map { String(format: "%02X", Int((Double($0) * 0.66 + Double($1) * 0.34).rounded())) }.joined()
    }
}

public extension Library {
    /// Notes older than a year whose sound may go: their words are there, and what he said is there as words too.
    func soundsToRetire(now: Date) -> [Note] {
        liveNotes.filter { n in
            n.hasSound && n.state == .ready && !n.shownWords.trimmed.isEmpty && n.comment != NoteWords.commentAsSound && now.timeIntervalSince(n.pressedAt) > 365 * 86_400
        }
    }
}
