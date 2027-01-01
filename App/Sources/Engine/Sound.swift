#if os(iOS)
import Foundation
import AVFoundation
import Speech
import PodcastCore

/// The iPhone's one sound session. Listening to a podcast is `.playback` (spoken audio); only while his comment
/// is recorded it is play-and-record, and right after it goes back — a Bluetooth headset drops to its telephone
/// quality for those seconds and no longer.
enum Sound {
    private static let queue = DispatchQueue(label: StoreFiles.bundleID + ".sound-session", qos: .userInitiated)
    private static var session: AVAudioSession { AVAudioSession.sharedInstance() }

    /// For listening. Quick, so it runs where it is called. False when iOS does not let the app have the sound now.
    @discardableResult
    static func playbackNow() -> Bool {
        do {
            if session.category != .playback || session.mode != .spokenAudio || !session.categoryOptions.isEmpty {
                try session.setCategory(.playback, mode: .spokenAudio, options: [])
            }
            try session.setActive(true)
            return true
        } catch { return false }
    }
    /// Back to listening after the comment. Changing a Bluetooth headset's kind of link can take a second, so
    /// it is done off the screen's thread.
    static func playback() async -> Bool {
        await withCheckedContinuation { c in
            queue.async {
                do {
                    try session.setCategory(.playback, mode: .spokenAudio, options: [])
                    try session.setActive(true)
                    c.resume(returning: true)
                } catch { c.resume(returning: false) }
            }
        }
    }
    /// For his comment: the microphone of the headset he wears (else the iPhone's own).
    static func record() async -> Bool {
        await withCheckedContinuation { c in
            queue.async {
                do {
                    try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothHFP, .defaultToSpeaker])
                    // Else no buzz is felt while the microphone listens (the second press).
                    try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
                    try session.setActive(true)
                    c.resume(returning: true)
                } catch { c.resume(returning: false) }
            }
        }
    }
    /// To say one line while nothing of ours plays: over whatever another app is playing, which only gets quieter.
    static func speakOverNow() {
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
    }
    static func doneSpeakingOver() {
        queue.async {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setCategory(.playback, mode: .spokenAudio, options: [])
        }
    }
    /// The name of the AirPlay speaker the sound goes to; nil otherwise.
    /// What is connected by wire or Bluetooth: "AirPods Pro"; nil = the device's own speaker.
    static var headphonesName: String? { session.currentRoute.outputs.first { [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .usbAudio, .carAudio].contains($0.portType) }?.portName }
    static var speakerName: String? { session.currentRoute.outputs.first { $0.portType == .airPlay }?.portName }
    /// Headphones, a headset, the car: sound that only he hears. (Not the iPhone's own loudspeaker.)
    static var isPrivate: Bool {
        session.currentRoute.outputs.contains { ![.builtInSpeaker, .builtInReceiver].contains($0.portType) }
    }
}

/// Says a short line aloud ("Kept") through the app's own sound session.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let voice = AVSpeechSynthesizer()
    private var waiting: CheckedContinuation<Void, Never>?
    private var turn = 0

    override init() {
        super.init()
        voice.delegate = self
        voice.usesApplicationAudioSession = true
    }

    /// Comes back when the line is said (or after five seconds, whatever happened).
    func say(_ text: String) async {
        finish()
        if voice.isSpeaking { voice.stopSpeaking(at: .immediate) }
        let line = AVSpeechUtterance(string: text)
        let english = Locale.preferredLanguages.first { $0.hasPrefix("en") } ?? "en-US"
        line.voice = AVSpeechSynthesisVoice(language: english) ?? AVSpeechSynthesisVoice(language: "en-US")
        turn += 1
        let mine = turn
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if let self, self.turn == mine { self.finish() }
        }
        await withCheckedContinuation { c in
            waiting = c
            voice.speak(line)
        }
    }
    private func finish() {
        turn += 1
        waiting?.resume()
        waiting = nil
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor in self.finish() } }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { Task { @MainActor in self.finish() } }
}

/// Records his spoken comment until he stops speaking (`CommentListener` decides).
@MainActor
final class CommentRecorder {
    private var recorder: AVAudioRecorder?
    private var stopAsked = false
    private(set) var isRecording = false
    /// He has begun to speak.
    private(set) var hasHeard = false

    /// A press, the pause button, a phone call: the comment ends here.
    func stop() { stopAsked = true }
    /// Before a new comment: an old "stop" does not count any more.
    func ready() { stopAsked = false; hasHeard = false; deafUntil = .distantPast }
    /// The iPhone buzzes: for a moment what the microphone hears is not his voice.
    func ignoreBuzz() { deafUntil = Date().addingTimeInterval(0.6) }
    private var deafUntil = Date.distantPast

    enum Result { case heard, nothing
        /// iOS did not let the microphone start (the iPhone is locked, or another app holds it).
        case refused }

    /// `.heard`: a voice was heard and the recording lies at `url`. Otherwise nothing is left there.
    /// `patience`: how long the recorder may take to really run before that counts as a refusal (a headset
    /// changing its kind of link needs a moment; a locked iPhone that says no should not hold the podcast long).
    func record(to url: URL, patience: Double = 0.7) async -> Result {
        guard !stopAsked else { return .nothing }
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
                                       AVEncoderBitRateKey: 32_000, AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue]
        guard let r = try? AVAudioRecorder(url: url, settings: settings) else { return .refused }
        r.isMeteringEnabled = true
        guard r.record() else { try? FileManager.default.removeItem(at: url); return .refused }
        recorder = r; isRecording = true
        var listener = CommentListener()
        var last = 0.0, refused = false, waited = 0.0
        while !stopAsked {
            try? await Task.sleep(for: .milliseconds(100))
            waited += 0.1
            let now = r.currentTime
            // It said yes but nothing runs: iOS holds the microphone back (asked from a locked iPhone).
            if !r.isRecording || (waited >= patience && now < 0.05) { refused = last < 0.05; break }
            // Not running yet: nothing to measure, and the three seconds for his first word have not begun.
            guard now >= 0.05 else { continue }
            r.updateMeters()
            let verdict = listener.hear(level: Date() < deafUntil ? -100 : Double(r.averagePower(forChannel: 0)), for: max(0.05, now - last))
            last = now
            hasHeard = listener.heard
            if verdict != .carryOn { break }
        }
        r.stop()
        recorder = nil; isRecording = false
        if listener.heard { return .heard }
        try? FileManager.default.removeItem(at: url)
        return refused ? .refused : .nothing
    }
}

/// The two things iOS asks him to allow. Asked while the app is on the screen, never from a locked pocket.
@MainActor
enum Permissions {
    private static var asked = false
    enum Microphone { case allowed, refused, notAsked }

    static var microphone: Microphone {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .allowed
        case .denied: .refused
        default: .notAsked
        }
    }
    /// At the first play with the app in front: the microphone (when he wants spoken comments) and speech.
    static func askOnce(comment: Bool) {
        guard !asked, Engine.isInFront else { return }
        asked = true
        Task {
            if comment, microphone == .notAsked { _ = await AVAudioApplication.requestRecordPermission() }
        }
    }
    static func askMicrophone() async -> Bool { await AVAudioApplication.requestRecordPermission() }
    nonisolated static func speech() async -> Bool {
        await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) } }
    }
}
#endif
