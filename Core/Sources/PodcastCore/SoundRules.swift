import Foundation
import os

// What the player does with the sound since 0.4: pauses it can jump over, the same loudness for every show, clearer
// voices. Numbers in, numbers out; tested without a file and without a loudspeaker.

/// What is known of an episode's sound file after reading it through once.
public struct SoundMap: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = SoundMap.currentVersion
    /// How loud its speech is, in dB below full; nil when nothing was heard.
    public var level: Double?
    /// The file's length in seconds.
    public var length: Double
    /// The parts to jump over: from, to, from, to … in seconds.
    public var skips: [Double]
    public init(level: Double?, length: Double, skips: [Double]) { self.level = level; self.length = length; self.skips = skips }
    /// Where to go on when he is at `t`; nil when nothing is to be jumped over there.
    public func target(at t: Double) -> Double? {
        // The first end after t (the ends stand at the odd places).
        var low = 0, high = skips.count / 2
        while low < high { let mid = (low + high) / 2; if skips[mid * 2 + 1] <= t { low = mid + 1 } else { high = mid } }
        guard low * 2 + 1 < skips.count, t >= skips[low * 2] - 0.05, skips[low * 2 + 1] - t > 0.15 else { return nil }
        return skips[low * 2 + 1]
    }
    public var starts: [Double] { stride(from: 0, to: skips.count - 1, by: 2).map { skips[$0] } }
    /// How much shorter the episode gets, in seconds.
    public var saved: Double { stride(from: 0, to: skips.count - 1, by: 2).reduce(0) { $0 + skips[$1 + 1] - skips[$1] } }
}

public enum Silences {
    /// A pause shorter than this is part of the speech.
    public static let shortest = 0.65
    /// So much of a pause stays at its beginning and at its end: no word is touched and the speech keeps breathing.
    public static let rest = 0.16

    /// The loudness of the speech: the mean of everything that is not much quieter than the rest.
    public static func speechLevel(_ levels: [Float]) -> Double? {
        func mean(above floor: Double) -> Double? {
            var sum = 0.0, n = 0
            for l in levels where Double(l) > floor { sum += pow(10, Double(l) / 10); n += 1 }
            return n > 0 ? 10 * log10(sum / Double(n)) : nil
        }
        guard let rough = mean(above: -55) else { return nil }
        return mean(above: max(-55, rough - 12)) ?? rough
    }
    /// `levels`: one loudness (dB) per `step` seconds. Silence is measured against the speech of this very episode;
    /// quiet music is not silence.
    public static func skips(_ levels: [Float], step: Double, speech: Double) -> [Double] {
        let limit = Float(min(-40, max(-65, speech - 26)))
        var out: [Double] = [], begin: Int?
        func close(_ end: Int) {
            guard let b = begin else { return }
            begin = nil
            let from = Double(b) * step, to = Double(end) * step
            if to - from >= shortest { out += [from + (b == 0 ? 0 : rest), to - rest] }
        }
        for (i, l) in levels.enumerated() { if l < limit { if begin == nil { begin = i } } else { close(i) } }
        // The silence at the very end is left alone: the episode ends by itself.
        return out
    }
}

/// Listens along and says how loud the speech is, for a sound that was not read through before (from the internet).
public struct LevelKeeper: Equatable, Sendable {
    /// Where every show ends up (dB below full), and how far the volume may be moved at most.
    public static let target = -19.0, most = 12.0
    private var power = 0.0
    public private(set) var heard = 0.0
    public init() {}
    public mutating func hear(power p: Double, for seconds: Double) {
        guard seconds > 0, p > 0.000_003, heard < 1 || p > power * 0.02 else { return }
        heard += seconds
        power += (p - power) * min(1, seconds / min(heard, 12))
    }
    /// nil until a second of speech was heard.
    public var level: Double? { heard >= 1 && power > 0 ? 10 * log10(power) : nil }
    /// How much louder or quieter, in dB.
    public static func gain(for level: Double?) -> Double { level.map { min(most, max(-most, target - $0)) } ?? 0 }
}

/// The work on the sound itself, called many times a second from the sound's own thread: it never waits and never asks for memory there.
/// Clearer voices: rumble goes, the band where consonants live comes up, quiet words come nearer to the loud ones.
/// The same loudness: one slow volume. At the end nothing ever gets louder than the file could be.
public final class SoundChain: @unchecked Sendable {
    public struct Want: Equatable, Sendable {
        public var clear: Bool, level: Bool
        /// The loudness of the speech when the file was read before (dB).
        public var known: Double?
        public init(clear: Bool, level: Bool, known: Double? = nil) { self.clear = clear; self.level = level; self.known = known }
    }
    public static let mostChannels = 8
    private let wish: OSAllocatedUnfairLock<Want>
    /// The channels' samples of this turn: the caller fills them in before `process`.
    public let lanes = UnsafeMutablePointer<UnsafeMutablePointer<Float>>.allocate(capacity: SoundChain.mostChannels)
    private let memory = UnsafeMutablePointer<Double>.allocate(capacity: SoundChain.mostChannels * 4)
    private var now: Want
    private var channels = 0, rate = 44_100.0
    private var keeper = LevelKeeper()
    private var mix = 0.0, volume = 1.0, envelope = 0.0, peak = 0.0
    private var low = (b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0), mid = (b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0)

    public init(_ want: Want) { wish = OSAllocatedUnfairLock(initialState: want); now = want; memory.initialize(repeating: 0, count: SoundChain.mostChannels * 4) }
    deinit { lanes.deallocate(); memory.deallocate() }
    public func set(_ want: Want) { wish.withLock { $0 = want } }

    /// Before the first sound, and after every change of the format.
    public func prepare(rate: Double, channels: Int) {
        self.rate = max(8000, rate); self.channels = min(channels, SoundChain.mostChannels)
        now = wish.withLock { $0 }
        mix = now.clear ? 1 : 0
        volume = now.level ? pow(10, LevelKeeper.gain(for: now.known) / 20) : 1
        // Rumble below 110 Hz goes (a second-order high pass).
        var w = 2 * Double.pi * 110 / self.rate, c = cos(w), al = sin(w) / (2 * 0.707), a0 = 1 + al
        low = ((1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - al) / a0)
        // 5 dB more around 2800 Hz.
        w = 2 * Double.pi * min(2800, self.rate * 0.4) / self.rate; c = cos(w); al = sin(w) / (2 * 0.8)
        let a = pow(10, 5.0 / 40); a0 = 1 + al / a
        mid = ((1 + al * a) / a0, -2 * c / a0, (1 - al * a) / a0, -2 * c / a0, (1 - al / a) / a0)
        reset()
    }
    /// After a jump: what was still ringing belongs to another place.
    public func reset() { memory.update(repeating: 0, count: SoundChain.mostChannels * 4); envelope = 0; peak = 0 }

    public func process(frames: Int, lanes given: Int) {
        let channels = min(self.channels, given)
        guard channels > 0, frames > 0 else { return }
        if let w = wish.withLockIfAvailable({ $0 }) { now = w }
        let wantMix = now.clear ? 1.0 : 0.0
        let wantVolume = now.level ? pow(10, LevelKeeper.gain(for: now.known ?? keeper.level) / 20) : 1.0
        // Nothing asked for and nothing left to fade: the sound goes through untouched.
        if !now.level, wantMix == 0, mix < 0.0001, abs(volume - 1) < 0.0001 { mix = 0; volume = 1; return }
        let slowMix = 1 - exp(-1 / (0.05 * rate)), slowVolume = 1 - exp(-1 / (0.6 * rate))
        let attack = 1 - exp(-1 / (0.004 * rate)), release = 1 - exp(-1 / (0.15 * rate)), fall = exp(-1 / (0.08 * rate))
        let edge = 0.05, ceiling = 0.95        // −26 dB; about −0.4 dB
        var sum = 0.0
        for i in 0..<frames {
            mix += (wantMix - mix) * slowMix; volume += (wantVolume - volume) * slowVolume
            var loud = 0.0
            // First round: the voice's band, and how loud it is over all channels.
            for ch in 0..<channels {
                let raw = Double(lanes[ch][i]), x = raw.isFinite ? raw : 0, m = memory + ch * 4
                sum += x * x
                let y = low.b0 * x + m[0]
                m[0] = low.b1 * x - low.a1 * y + m[1]; m[1] = low.b2 * x - low.a2 * y
                let z = mid.b0 * y + m[2]
                m[2] = mid.b1 * y - mid.a1 * z + m[3]; m[3] = mid.b2 * y - mid.a2 * z
                loud = max(loud, abs(z))
                // The band's sound waits in the lane; what the file said is needed only as long as it fades.
                lanes[ch][i] = Float(mix > 0.9999 ? z : x + (z - x) * mix)
            }
            envelope += (loud - envelope) * (loud > envelope ? attack : release)
            // Above the edge only two fifths of the rise stay; the whole comes up by 9 dB. Measured after the
            // loudness was evened out, or a quiet and a loud show would end far apart.
            let here = envelope * volume
            let press = here > edge ? pow(here / edge, -0.6) * 2.8 : 2.8
            let gain = (1 + (press - 1) * mix) * volume
            var top = 0.0
            for ch in 0..<channels { top = max(top, abs(Double(lanes[ch][i])) * gain) }
            peak = max(top, peak * fall)
            let hold = peak > ceiling ? ceiling / peak : 1
            for ch in 0..<channels { lanes[ch][i] = Float(Double(lanes[ch][i]) * gain * hold) }
        }
        if now.level { keeper.hear(power: sum / Double(frames * channels), for: Double(frames) / rate) }
    }
}
