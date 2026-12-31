import Foundation
import PodcastCore

/// The show's own transcript of an episode, when its feed offers one: fetched from the show's address (as the feed and
/// the sound are), and used only where it says what the iPhone heard. Kept in memory, not on the iPhone's storage.
enum ShowTranscript {
    private actor Kept {
        static let shared = Kept()
        private var lists: [(address: String, words: [String])] = []
        func words(_ address: String) -> [String]? { lists.first { $0.address == address }?.words }
        func keep(_ address: String, _ words: [String]) { lists.removeAll { $0.address == address }; lists.append((address, words)); if lists.count > 3 { lists.removeFirst() } }
    }
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15; c.timeoutIntervalForResource = 30
        return URLSession(configuration: c)
    }()

    /// nil: no internet, not readable, or it does not say the same. The iPhone's own words are used then.
    static func words(_ link: FeedTranscript, heard: [TimedWord]) async -> [TimedWord]? {
        var all = await Kept.shared.words(link.address)
        if all == nil {
            guard let url = URL(string: link.address), let (data, response) = try? await session.data(from: url), data.count < 8_000_000,
                  (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { return nil }
            let read = await Task.detached(priority: .utility) { FeedTranscript.words(data, kind: link.kind) }.value
            guard !read.isEmpty else { return nil }
            await Kept.shared.keep(link.address, read)
            all = read
        }
        guard let all else { return nil }
        return await Task.detached(priority: .utility) { FeedTranscript.matching(heard, in: all) }.value
    }
}
