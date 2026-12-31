import Foundation

// The pure rules behind "nothing is ever lost and a removal never comes back". No disk here: the Store calls
// these and they are tested. Removed records keep their tombstone for good.

public extension Library {
    /// How many of every kind, for proving a copy or a file.
    struct Counts: Equatable, Sendable { public var shows = 0, episodes = 0, notes = 0, queue = 0, names = 0, unreadable = 0, unknown = 0 }
    var counts: Counts {
        Counts(shows: shows.items.count, episodes: episodes.items.count, notes: notes.items.count, queue: queue.entries.items.count, names: names.items.count,
               unreadable: shows.unreadable.count + episodes.unreadable.count + notes.unreadable.count + queue.entries.unreadable.count + names.unreadable.count, unknown: extra.count)
    }
    /// No record of any kind. A file that holds nothing is never written: it could only ever replace something.
    var holdsNothing: Bool { counts == Counts() }
    var isEmpty: Bool { holdsNothing }
}

public enum DataGuard {
    public struct Restored: Equatable {
        public var data: Library
        public var removed: Int
        public var broughtBack: Int
    }

    /// Everything as it was in a safety copy, in a form that HOLDS on every device: restored records are stamped
    /// "now", and what exists now but not in the copy is removed with a tombstone, never silently.
    public static func restored(copy: Library, current: Library, now: Date = .stamp) -> Restored {
        var out = Library.merged(current, copy)      // format, unknown parts and unreadable entries of both
        var removed = 0, back = 0
        func go<T: Record>(_ inCopyList: Records<T>, _ inCurrentList: Records<T>) -> [T] {
            var list = inCopyList.items
            let inCopy = Set(list.map(\.id))
            for i in list.indices {
                let live = !list[i].isRemoved
                list[i].stampAll(now)
                // Removed since on some device: only "put back" lifts that tombstone.
                if live, let r = inCurrentList[list[i].id]?.removedAt { list[i].removedAt = r; list[i].putBackAt = now }
                if live { back += 1 }
            }
            for var r in inCurrentList.items where !inCopy.contains(r.id) {
                if !r.isRemoved { removed += 1; r.removedAt = now }
                r.changedAt = now
                list.append(r)
            }
            return list
        }
        out.shows.items = go(copy.shows, current.shows); out.episodes.items = go(copy.episodes, current.episodes)
        out.notes.items = go(copy.notes, current.notes); out.queue.entries.items = go(copy.queue.entries, current.queue.entries)
        out.names.items = go(copy.names, current.names)
        out.settings = copy.settings; out.settings.changedAt = now
        return Restored(data: out, removed: removed, broughtBack: back)
    }

    /// The proof before a file is written: the bytes decode again and hold the same number of every kind.
    public static func bytesHold(_ bytes: Data, _ data: Library) -> Bool {
        guard let back = try? JSONDecoder.app.decode(Library.self, from: bytes) else { return false }
        return back.counts == data.counts
    }
}
