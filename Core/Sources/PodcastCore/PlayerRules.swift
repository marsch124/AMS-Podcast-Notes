import Foundation

// The player's small rules since 0.4: jumps, back after a pause, a show's own speed, its opening and its end,
// the mobile network. No disk, no sound, no screens.

public enum Jump {
    /// The lengths a jump can have, in seconds (Apple has a sign with the number for each).
    public static let choices = [10, 15, 30, 45, 60]
    /// The nearest length there is (a file from elsewhere may hold any number).
    public static func tidy(_ seconds: Int) -> Int { choices.min { (abs($0 - seconds), $0) < (abs($1 - seconds), $1) } ?? 30 }
}

/// After a pause the podcast starts a few seconds earlier, so that he is back in the sentence.
public enum StepBack {
    public static let choices = [0, 3, 5, 10]
    /// Where to carry on. Never before the start, and never back into an opening that is jumped over.
    public static func place(_ position: Double, back: Int, opening: Double = 0) -> Double {
        let floor = position >= opening ? max(0, opening) : 0
        return max(min(position, floor), position - Double(max(0, back)))
    }
}

/// The opening and the end of a show that are jumped over (Show settings).
public enum ShowEnds {
    public static let longest = 300.0, step = 5.0
    /// So much must be left of an episode, else nothing of it is jumped over (a trailer).
    static let least = 60.0
    static func fits(duration: Double, opening: Double, end: Double) -> Bool { duration - opening - end >= least }
    /// Where an episode begins that he starts from its beginning. `duration` 0 = not known yet.
    public static func start(opening: Double, end: Double, duration: Double) -> Double {
        guard opening > 0, duration <= 0 || fits(duration: duration, opening: opening, end: end) else { return 0 }
        return opening
    }
    /// Where it counts as over; nil = only at its real end.
    public static func stop(opening: Double, end: Double, duration: Double) -> Double? {
        guard end > 0, duration > 0, fits(duration: duration, opening: opening, end: end) else { return nil }
        return duration - end
    }
}

/// New episodes that come by themselves: may they use the mobile network?
public enum MobileDownloads: String, CaseIterable, Sendable {
    case never, small, always
    /// "Small": about an hour of a usual podcast.
    public static let smallBytes = 60_000_000
    public var title: String { switch self { case .never: "Never"; case .small: "Small"; case .always: "Always" } }
    /// `bytes` 0 = the feed does not say; then the length tells (128 kbit a second). Nothing known: not small.
    public func allows(bytes: Int, duration: Double, isVideo: Bool = false) -> Bool {
        switch self {
        case .never: return false
        case .always: return true
        case .small:
            // Some feeds write a few bytes as a stand-in.
            let size = bytes > 1000 ? bytes : isVideo ? 0 : duration.isFinite ? Int(min(360_000, max(0, duration)) * 16_000) : 0
            return size > 0 && size <= MobileDownloads.smallBytes
        }
    }
}

public extension EpisodeLine {
    /// How far he has listened, 0 … 1, for the bar under an episode; nil when he has not started or has finished it.
    static func part(position: Double, duration: Double, played: Bool) -> Double? {
        guard !played, position > 0, duration > 0 else { return nil }
        return min(1, position / duration)
    }
}
