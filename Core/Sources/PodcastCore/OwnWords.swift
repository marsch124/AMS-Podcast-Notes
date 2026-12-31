import Foundation

/// His own words, when the note changed on another device while he was writing.
public enum OwnWords {
    /// What to save: `start` stood there when he opened the page, `mine` is what he typed, `stored` is there now.
    /// Nothing anybody wrote goes missing: when both changed it, both stay, the other device's first.
    public static func merged(start: String, mine: String, stored: String) -> String {
        if mine == start || mine.isEmpty && stored != start { return stored }
        if stored == start || stored == mine || stored.isEmpty { return mine }
        // One holds the other's lines whole: that one is enough.
        if hasLines(stored, of: mine) { return stored }
        if hasLines(mine, of: stored) { return mine }
        return stored + "\n\n" + mine
    }
    private static func hasLines(_ long: String, of short: String) -> Bool { ("\n" + long + "\n").contains("\n" + short + "\n") }
}
