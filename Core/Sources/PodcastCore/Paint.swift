import Foundation

/// The paint box: each part of the app has ONE colour of its own, for headings, buttons and marks. Day and night
/// (night a little lighter). No teal. Red is for a real failure only, never for Remove.
public enum Paint {
    public struct Pair: Equatable, Sendable { public let day, night: String }
    /// Listen (the player).
    public static let listen = Pair(day: "2F62C9", night: "5C8AF0")
    /// Notes (the list).
    public static let notes = Pair(day: "2E7D3A", night: "4FA85C")
    /// One note.
    public static let note = Pair(day: "7449C4", night: "9B78E6")
    /// Shows and the queue.
    public static let shows = Pair(day: "4B4FBF", night: "7C80EA")
    /// The Keep button and the mark of a kept note.
    public static let keep = Pair(day: "B07A12", night: "D69A2A")
    public static let settings = Pair(day: "5B6472", night: "8A94A6")
    /// A real failure.
    public static let alarm = Pair(day: "D92D20", night: "FF6B5E")
}
