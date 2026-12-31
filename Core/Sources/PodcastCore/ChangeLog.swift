import Foundation

/// What's new: every version, newest first, in plain words.
public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String, date: String, new: [String], changed: [String], fixed: [String]
    public var id: String { version }
}
public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.1", date: "31 Dec 2026", new: [
            "The first version. AMS Podcast Notes plays your podcasts and keeps notes while you listen.",
        ], changed: [], fixed: []),
    ]
    public static var newest: ChangeEntry { entries[0] }
}
