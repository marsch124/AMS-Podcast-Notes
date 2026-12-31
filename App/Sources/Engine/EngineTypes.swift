import Foundation
import PodcastCore

// The small types the engine and the screens share. Every one is described in Docs/INTERFACES.md.
// Change one only together with that file.

/// What is loaded in the player.
struct PlayingEpisode: Equatable, Identifiable {
    var show: Show
    var episode: EpisodeMark
    /// The show's picture (the episode's own, when the feed has one).
    var artwork: URL?
    /// The episode's id (`EpisodeMark.id`).
    var id: String { episode.id }
}

/// Where a press came from.
enum KeepSource: String, Sendable {
    /// The big Keep button on the Listen page.
    case button
    /// AirPods triple press or the Garmin's back button (the system's "previous track").
    case remote
    /// The Lock Screen / Control Centre button, Siri, or the Action button (all one intent).
    case intent
}

/// An episode's audio file on this device.
enum DownloadState: Equatable, Sendable {
    case none
    /// 0 … 1.
    case loading(Double)
    case here
    /// Why not, in plain words.
    case failed(String)
}

/// A show found by name in Apple's podcast search.
struct FoundShow: Equatable, Identifiable, Sendable {
    var title: String
    var author: String
    var feed: String
    var artwork: String
    var id: String { Show.id(forFeed: feed) }
    static let sample = [
        FoundShow(title: "The Morning Desk", author: "Halden Audio", feed: "https://feeds.example.com/morning-desk", artwork: ""),
        FoundShow(title: "Morning Pages Radio", author: "Tove Lind", feed: "https://feeds.example.com/morning-pages", artwork: ""),
    ]
}
