import Foundation

/// What arrived while he practised.
enum PracticePress: String, CaseIterable, Sendable {
    /// AirPods double press, the watch's skip button.
    case next
    /// AirPods triple press, the watch's back button.
    case previous
    /// The Lock Screen button, Siri, the Action button.
    case intent
    /// One press: play and pause.
    case single
}

#if os(iOS)
import AVFoundation
import MediaPlayer
import Observation

/// The practice: a soft tick plays, because iOS sends the buttons of headphones and watch only to the app that is
/// playing. Every press shows on the page; nothing is kept and the podcast does not move.
@MainActor @Observable
final class Practice {
    private(set) var isOn = false
    /// How often each press has arrived since he began.
    private(set) var arrived: [PracticePress: Int] = [:]
    private(set) var last: PracticePress?
    @ObservationIgnored private var tick: AVAudioPlayer?
    @ObservationIgnored private var ends: Task<Void, Never>?

    func start(_ player: Player) {
        guard !isOn else { return }
        arrived = [:]; last = nil; isOn = true
        guard !Engine.isQuiet else { if LaunchArg.has("-arrived") { take(.previous) }; return }
        player.pause()
        player.practice = { [weak self, weak player] in self?.take($0); if let player { self?.endSoon(player) } }
        Sound.playbackNow()
        tick = try? AVAudioPlayer(data: Practice.sound)
        tick?.numberOfLoops = -1
        tick?.play()
        endSoon(player)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Practise the press", MPMediaItemPropertyArtist: "Podcast Notes",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0, MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0, MPNowPlayingInfoPropertyIsLiveStream: true,
        ]
    }
    func stop(_ player: Player) {
        guard isOn else { return }
        isOn = false; ends?.cancel()
        tick?.stop(); tick = nil
        if !Engine.isQuiet { player.practiceEnded() }
    }
    /// Two minutes without a press (the page forgotten, the iPhone in the pocket): it ends by itself, so that real presses keep notes again.
    private func endSoon(_ player: Player) {
        ends?.cancel()
        ends = Task { [weak self, weak player] in
            try? await Task.sleep(for: .seconds(120))
            guard !Task.isCancelled, let self, let player else { return }
            self.stop(player)
        }
    }
    private func take(_ press: PracticePress) {
        arrived[press, default: 0] += 1; last = press
        // A pause pressed on the headphones may have stopped the tick: it must go on, or the next press goes elsewhere.
        if !Engine.isQuiet, tick?.isPlaying == false { tick?.play() }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// Two seconds: one soft tick, then silence (a small sound file made here).
    private static let sound: Data = {
        let rate = 22_050, count = rate * 2
        var samples = Data(capacity: count * 2)
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            let v = t < 0.12 ? sin(2 * .pi * 520 * t) * exp(-t * 40) * 0.18 : 0
            withUnsafeBytes(of: Int16(v * 32_000).littleEndian) { samples.append(contentsOf: $0) }
        }
        var d = Data()
        func put(_ s: String) { d.append(contentsOf: s.utf8) }
        func put32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func put16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        put("RIFF"); put32(36 + samples.count); put("WAVEfmt "); put32(16); put16(1); put16(1); put32(rate); put32(rate * 2); put16(2); put16(16)
        put("data"); put32(samples.count)
        return d + samples
    }()
}
#endif
