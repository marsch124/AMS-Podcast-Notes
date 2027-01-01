import Foundation
import PodcastCore
#if os(iOS)
import UIKit
#endif

/// What every engine part shares: when to stay silent, where this device keeps its own files, plain words for errors.
enum Engine {
    /// Pictures and screen tests (`-sample`, `-uiTesting`): never sound, the microphone, speech or the network.
    static var isQuiet: Bool { Store.isSample || Store.isUITesting }
    /// Podcasts are played, fetched and turned into notes on iPhone and iPad only; the Mac reads notes.
    static var plays: Bool {
        #if os(iOS)
        return !isQuiet
        #else
        return false
        #endif
    }

    /// A folder of this device's own (Application Support, never iCloud), made when asked for and kept out of backups.
    static func folder(_ name: String) -> URL {
        var url = StoreFiles.localRoot().appendingPathComponent(name, isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return url
    }
    /// A short name that is safe as a file name, the same for the same text.
    static func fileKey(_ text: String) -> String { String(StoreFiles.sha256(Data(text.utf8)).prefix(24)) }

    static func isNoInternet(_ error: Error) -> Bool {
        let e = error as NSError
        guard e.domain == NSURLErrorDomain else { return false }
        return [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
                NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed, NSURLErrorTimedOut, NSURLErrorCannotConnectToHost].contains(e.code)
    }

    @MainActor static var isInBack: Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .background
        #else
        return false
        #endif
    }
    @MainActor static var isInFront: Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .active
        #else
        return true
        #endif
    }
}

/// Reads and writes a small file of this device's own, off the screen's thread when writing.
enum LocalFile {
    /// What a small file of this device's own holds. `outOfReach`: it is there but iOS does not hand it out (the
    /// iPhone was switched on and never unlocked) — then nothing may be saved over it until it could be read.
    enum Found<T> { case value(T), absent, outOfReach }
    static func look<T: Decodable>(_ type: T.Type, _ url: URL) -> Found<T> {
        guard let raw = try? Data(contentsOf: url) else { return FileManager.default.fileExists(atPath: url.path) ? .outOfReach : .absent }
        // A file that opens but makes no sense holds nothing worth waiting for.
        return (try? JSONDecoder().decode(T.self, from: raw)).map { .value($0) } ?? .absent
    }
    static func read<T: Decodable>(_ type: T.Type, _ url: URL) -> T? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: raw)
    }
    static func write<T: Encodable & Sendable>(_ value: T, to url: URL) {
        DispatchQueue.global(qos: .utility).async {
            guard let raw = try? JSONEncoder().encode(value) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? raw.write(to: url, options: .atomic)
        }
    }
}
