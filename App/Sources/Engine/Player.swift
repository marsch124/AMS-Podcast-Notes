import Foundation
import Observation
import AVFoundation
import PodcastCore
#if os(iOS)
import UIKit
import MediaPlayer
#endif

/// The podcast player, and the press that keeps a note.
///
/// It plays the episode's file when it is on the iPhone, otherwise it plays from the internet and fetches the
/// file meanwhile. The sound session is `.playback` (spoken audio) and plays on with the screen off.
/// What the buttons outside the app do (Lock Screen, headphones, watch, car): see `setUpRemote`.
/// The press: see `keep(from:)` and `afterPress`. With `-sample` it shows an invented episode at 23:41 and never
/// makes a sound. On the Mac nothing plays.
@MainActor @Observable
final class Player {
    private(set) var current: PlayingEpisode?
    private(set) var isPlaying = false
    /// In seconds of the episode.
    private(set) var position: TimeInterval = 0
    /// 0 = not known yet.
    private(set) var duration: TimeInterval = 0
    /// The speed of what is loaded: the show's own, else the one of all shows.
    private(set) var speed: Double = 1
    /// The kitchen speaker's name while the sound goes there; nil on headphones and the iPhone itself.
    private(set) var speakerName: String?
    /// When the sleep timer stops the podcast; nil = off.
    private(set) var sleepEndsAt: Date?
    /// The sleep timer of the kind "at the end of this episode".
    private(set) var sleepsAtEndOfEpisode = false
    /// The moments of the notes kept in the current episode (seconds), for marks on the time line.
    var notesKeptInCurrent: [TimeInterval] { current.map { store.data.noteTimes(inEpisode: $0.id) } ?? [] }
    /// The short line after a press: "Kept", or why not ("Nothing is playing"). Goes by itself after a moment.
    private(set) var lastKeepMessage: String?
    /// Why it does not play, in plain words; nil when all is well.
    private(set) var problem: String?
    /// The podcast has paused and the microphone listens for his spoken comment.
    private(set) var isListeningForComment = false

    static let nothingPlaying = "Nothing is playing"
    static let waitingForInternet = "Waiting for the internet"

    private let store: Store
    private let downloads: Downloads
    private let noteMaker: NoteMaker

    @ObservationIgnored private var engine: AVPlayer?
    /// The episode whose sound is loaded in `engine` (`current` can be shown before anything is loaded).
    @ObservationIgnored private var loadedID: String?
    @ObservationIgnored private var ticker: Any?
    @ObservationIgnored private var itemWatch: NSKeyValueObservation?
    @ObservationIgnored private var watches: [NSObjectProtocol] = []
    @ObservationIgnored private var lastSaved = Date.distantPast
    @ObservationIgnored private var isSeeking = false
    @ObservationIgnored private var seekTurn = 0
    /// Where it stood when it was paused; nil once he moved it himself. Play begins a few seconds before it.
    @ObservationIgnored private var pausedPosition: Double?
    /// It began after the show's opening by itself (not at a place he chose).
    @ObservationIgnored private var beganAfterOpening = false
    /// He is listening to the show's end by his own wish: it is not cut off.
    @ObservationIgnored private var wantsTheEnd = false
    /// What is known of the loaded episode's file: its loudness and its silences.
    @ObservationIgnored private var map: (id: String, map: SoundMap)?
    @ObservationIgnored private var mapWork: (id: String, task: Task<Void, Never>)?
    @ObservationIgnored private var silenceWatch: Any?
    @ObservationIgnored private var lastSettings: AppSettings?
    /// Where to start once the loaded sound is ready (a jump asked for before that would be dropped).
    @ObservationIgnored private var startAt: Double?
    @ObservationIgnored private var messageTurn = 0
    /// Notes whose seconds after the press are still playing: note id → the end of its part.
    @ObservationIgnored private var tails: [String: Double] = [:]
    @ObservationIgnored private var lastPress: Date?
    /// The note of the last press; how much further back it went by pressing again; and what the voice still has to say about it.
    @ObservationIgnored private var lastNoteID: String?
    @ObservationIgnored private var lastKeptSeconds = 0.0
    @ObservationIgnored private var furtherLine: String?
    @ObservationIgnored private var isAfterPress = false
    @ObservationIgnored private var unreadable: String?
    /// A note that may still go further back: it is not cut yet.
    @ObservationIgnored private var settling: String?
    /// While he practises, every press goes to the practice page and does nothing else.
    @ObservationIgnored var practice: ((PracticePress) -> Void)?
    /// A phone call, Siri or another app has taken the sound.
    @ObservationIgnored private var isInterrupted = false
    @ObservationIgnored private var resumeAfterInterruption = false
    /// The route changes by the app's own doing (the comment): not "the headphones left".
    @ObservationIgnored private var ownRouteChangeUntil = Date.distantPast
    /// When it last stopped playing (a pause, a call, the end); nil = not since the app started.
    @ObservationIgnored private var pausedAt: Date?
    /// The loaded sound comes from the internet, not from the episode's file.
    private(set) var loadedIsStream = false
    /// The episode that just played to its end: a press right after it is meant for its last half minute.
    @ObservationIgnored private var ended: (episode: PlayingEpisode, length: Double, at: Date, streamed: Bool)?
    @ObservationIgnored private var flowWatch: NSKeyValueObservation?
    @ObservationIgnored private var stallTurn = 0
    @ObservationIgnored private var stalledSince: Date?
    /// iOS refused the microphone while the app was not on the screen: not tried again until it has been in front.
    @ObservationIgnored private var recordRefused = false
    #if os(iOS)
    @ObservationIgnored private var chain: SoundChain?
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private let recorder = CommentRecorder()
    @ObservationIgnored private var artwork: (address: String, picture: MPMediaItemArtwork)?
    #endif

    init(store: Store, downloads: Downloads, noteMaker: NoteMaker, clips: Clips? = nil) {
        self.store = store; self.downloads = downloads; self.noteMaker = noteMaker
        speed = store.data.speed(forShow: store.data.inProgress.first?.showID)
        if Store.isSample {
            if !LaunchArg.has("-empty"), let e = store.data.inProgress.first, let show = store.data.show(e.showID) {
                current = PlayingEpisode(show: show, episode: e, artwork: nil)
                position = e.position; duration = e.duration
            }
            return
        }
        guard Engine.plays else { return }
        // Where he stopped last time is in the player again, ready to carry on.
        if let e = store.data.inProgress.first, let show = store.data.show(e.showID) {
            current = PlayingEpisode(show: show, episode: e, artwork: URL(string: show.artwork))
            position = e.position; duration = e.duration; pausedPosition = e.position
        }
        noteMaker.isTailPlaying = { [weak self] note in self.map { $0.settling == note.id || ($0.tails[note.id] != nil && $0.current?.id == note.episodeID) } ?? false }
        downloads.isInUse = { [weak self] id in self?.current?.id == id }
        clips?.beforePlaying = { [weak self] in self?.pause() }
        // The episode's file arrived while its sound from the internet is stuck: carry on from the file.
        downloads.onChange { [weak self] in self?.switchToFile(); self?.readSound() }
        watchStore()
        #if os(iOS)
        setUpSession()
        setUpRemote()
        #endif
    }

    // MARK: Playing

    /// Plays an episode from a feed's list, from where he stopped. (Remembers it in the store.)
    func play(_ episode: FeedEpisode) { if let m = store.remember(episode) { play(m) } }

    /// Plays an episode he touched before (the queue, "carry on").
    func play(_ episode: EpisodeMark) {
        guard let show = store.data.show(episode.showID) else { problem = "This show is not in your list any more."; return }
        if Engine.isQuiet {
            current = PlayingEpisode(show: show, episode: episode, artwork: URL(string: show.artwork))
            position = episode.position; duration = episode.duration; isPlaying = true
            return
        }
        guard Engine.plays else { problem = "Listening is on the iPhone and iPad."; return }
        if current?.id == episode.id, loadedID == episode.id { resume(); return }
        leave()
        let mark = store.data.episode(episode.id) ?? episode
        // Finished before, or stopped in its last seconds: from the start.
        let nearEnd = mark.duration > 0 && mark.position > mark.duration - 5
        let fresh = mark.played || nearEnd || mark.position <= 0
        let opening = ShowEnds.start(opening: show.skipStart, end: show.skipEnd, duration: mark.duration)
        let from = fresh ? opening : StepBack.place(mark.position, back: store.data.settings.stepBack, opening: opening)
        beganAfterOpening = fresh && opening > 0
        pausedPosition = nil
        if mark.played || nearEnd { store.editEpisode(mark.id) { $0.played = false; $0.position = 0 } }
        current = PlayingEpisode(show: show, episode: mark, artwork: URL(string: show.artwork))
        position = from; duration = mark.duration
        setSpeedOfShow()
        if store.data.queue.contains(mark.id) { store.queueTake(mark.id) }
        load()
    }

    /// Plays an episode from a given place (a note's time): the jump waits until the sound is ready.
    func play(_ episode: FeedEpisode, at seconds: TimeInterval) { if let m = store.remember(episode) { play(m, at: seconds) } }
    func play(_ episode: EpisodeMark, at seconds: TimeInterval) {
        let wanted = max(0, seconds)
        if Engine.plays, current?.id == episode.id, loadedID == episode.id { seek(to: wanted); resume(); return }
        // Written down first, so that `play` starts there (and not "from the start" because it was finished).
        if Engine.plays, store.data.episode(episode.id) != nil { store.editEpisode(episode.id) { $0.position = wanted; $0.played = false } }
        play(episode)
        guard current?.id == episode.id else { return }
        if Engine.isQuiet { position = wanted } else if abs(position - wanted) > 1 { seek(to: wanted) }
    }

    /// Play or pause.
    func toggle() {
        guard current != nil else { return }
        if Engine.isQuiet { isPlaying.toggle(); return }
        if isPlaying { pause() } else { resume() }
    }

    func seek(to seconds: TimeInterval) {
        let wanted = max(0, duration > 0 ? min(seconds, duration) : seconds)
        position = wanted
        pausedPosition = nil; beganAfterOpening = false
        wantsTheEnd = endOfShow.map { wanted >= $0 } ?? false
        guard Engine.plays, let cur = current else { return }
        guard let engine, loadedID == cur.id else {
            // Nothing is loaded yet: it will start there.
            store.editEpisode(cur.id) { $0.position = wanted }
            return
        }
        // The sound is still being opened: the jump is made the moment it is ready.
        guard engine.currentItem?.status == .readyToPlay else { startAt = wanted; return }
        jump(engine, to: wanted)
    }
    /// `exact`: over a silence, where a fifth of a second would touch a word.
    private func jump(_ engine: AVPlayer, to wanted: Double, exact: Bool = false) {
        isSeeking = true
        seekTurn += 1
        let mine = seekTurn, off = exact ? CMTime.zero : CMTime(seconds: 0.2, preferredTimescale: 600)
        engine.seek(to: CMTime(seconds: wanted, preferredTimescale: 44_100), toleranceBefore: off, toleranceAfter: off) { [weak self] _ in
            Task { @MainActor in
                // A newer jump is on its way: that one says when it is over.
                guard let self, self.seekTurn == mine else { return }
                self.isSeeking = false
                self.checkTails()
                self.tellNowPlaying()
            }
        }
    }
    func jump(by seconds: TimeInterval) { seek(to: livePosition + seconds) }
    /// The two jump buttons, as long as Settings says.
    func jumpBack() { jump(by: -Double(store.data.settings.jumpBack)) }
    func jumpAhead() { jump(by: Double(store.data.settings.jumpAhead)) }
    /// To the next chapter, or to the start of this one (just begun: of the one before).
    func chapter(next: Bool, of list: [Chapter]) {
        if next { if let to = Chapters.next(from: livePosition, in: list) { seek(to: to) } } else { seek(to: Chapters.previous(from: livePosition, in: list)) }
    }

    /// 0.8 … 3, for what is playing: the show's own speed when it has one, else the speed of all shows. The voices keep their pitch.
    func setSpeed(_ wanted: Double) {
        let new = AppSettings.speed(wanted)
        if hasOwnSpeed, let id = current?.show.id { store.editShow(id) { $0.speed = new } } else { store.editSettings { $0.speed = new } }
        setSpeedOfShow()
    }
    /// The show in the player has a speed of its own.
    var hasOwnSpeed: Bool { current.flatMap { store.data.show($0.show.id)?.speed } != nil }
    /// On: this show keeps the speed it has now, whatever the others do. Off: it goes with all shows again.
    func setOwnSpeed(_ on: Bool) {
        guard let id = current?.show.id else { return }
        let now = speed
        store.editShow(id) { $0.speed = on ? now : nil }
        setSpeedOfShow()
    }
    private func setSpeedOfShow() {
        let new = store.data.speed(forShow: current?.show.id)
        guard new != speed else { return }
        speed = new
        guard let engine else { return }
        engine.defaultRate = Float(speed)
        if engine.rate > 0 { engine.rate = Float(speed) }
        tellNowPlaying()
    }

    /// Settings or the show changed, here or on another device: speed, jumps and sound follow while it plays.
    private func watchStore() {
        withObservationTracking { _ = store.data } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.watchStore()
                self.setSpeedOfShow()
                #if os(iOS)
                self.setRemoteJumps()
                #endif
                if self.store.data.settings != self.lastSettings { self.lastSettings = self.store.data.settings; self.soundWishes() }
            }
        }
    }

    /// nil or 0 = off (also the "end of the episode" kind).
    func setSleep(minutes: Int?) {
        sleepsAtEndOfEpisode = false
        sleepEndsAt = minutes.flatMap { $0 > 0 ? Date().addingTimeInterval(Double($0) * 60) : nil }
    }
    /// Stops when this episode ends; the queue's next one does not start.
    func setSleepAtEndOfEpisode() { sleepEndsAt = nil; sleepsAtEndOfEpisode = true }

    /// The next episode of the queue.
    func playNext() { if let next = store.data.queued.first { store.queueTake(next.id); play(next) } }

    /// He (or a button, a phone call, the sleep timer) pauses.
    func pause() {
        guard Engine.plays else { if Engine.isQuiet { isPlaying = false }; return }
        // During his comment: the comment ends here and the podcast stays quiet.
        if isListeningForComment { isPlaying = false; pausedAt = Date(); endComment(); return }
        guard isPlaying || (engine?.rate ?? 0) > 0 else { return }
        engine?.pause()
        isPlaying = false
        pausedAt = Date()
        defer { pausedPosition = position }
        stallTurn += 1
        stalledSince = nil
        if problem == Player.waitingForInternet { problem = nil }
        if !isSeeking, startAt == nil, let t = engine?.currentTime().seconds, t.isFinite, loadedID == current?.id { position = t }
        savePosition()
        endTails()
        tellNowPlaying()
    }

    private func resume() {
        guard Engine.plays, let cur = current else { return }
        // During his comment: the comment ends here and the podcast carries on.
        if isListeningForComment { isPlaying = true; endComment(); return }
        if loadedID != cur.id || engine?.currentItem == nil || engine?.currentItem?.status == .failed {
            // It stands at its end (it finished a while ago): play starts it from the beginning.
            if duration > 0, position > duration - 5 {
                let show = store.data.show(cur.show.id) ?? cur.show
                position = ShowEnds.start(opening: show.skipStart, end: show.skipEnd, duration: duration)
                beganAfterOpening = position > 0
            } else { goBackAfterPause() }
            load()
            return
        }
        // Paused while it came from the internet, and its file is here now and just as long: on from the file.
        if fileCanTakeOver {
            if startAt == nil { position = livePosition }
            goBackAfterPause()
            load()
            return
        }
        if goBackAfterPause(), let engine {
            if engine.currentItem?.status == .readyToPlay { jump(engine, to: position) } else { startAt = position }
        }
        start()
    }

    /// It plays from the internet, and its file is here and just as long (another length: other adverts, other times).
    private var fileCanTakeOver: Bool {
        guard loadedIsStream, let cur = current, loadedID == cur.id, let map, map.id == cur.id, duration > 0, abs(map.map.length - duration) < 1 else { return false }
        return downloads.localFile(for: cur.id) != nil
    }
    /// Silence can only be skipped in the file: while he listens, the file takes over where the internet's copy is.
    private func goOnFromFile() {
        guard loadedIsStream, isPlaying, store.data.settings.skipSilence, !isListeningForComment, !isAfterPress, !isSeeking, startAt == nil, engine?.timeControlStatus == .playing, fileCanTakeOver else { return }
        position = livePosition
        load()
    }

    /// After a pause: a few seconds earlier (Settings), unless he moved it meanwhile.
    @discardableResult
    private func goBackAfterPause() -> Bool {
        guard let at = pausedPosition, let cur = current else { return false }
        pausedPosition = nil
        let to = StepBack.place(at, back: store.data.settings.stepBack, opening: (store.data.show(cur.show.id) ?? cur.show).skipStart)
        guard at - to > 0.1 else { return false }
        position = to
        return true
    }
    /// Where the show's end begins that is jumped over; nil = it plays to its real end.
    private var endOfShow: Double? {
        guard let cur = current else { return nil }
        let show = store.data.show(cur.show.id) ?? cur.show
        return ShowEnds.stop(opening: show.skipStart, end: show.skipEnd, duration: duration)
    }

    /// The seconds of the episode right now (the screen's `position` is half a second behind at most).
    private var livePosition: TimeInterval {
        guard !isSeeking, startAt == nil, let engine, loadedID == current?.id, engine.currentItem?.status == .readyToPlay else { return position }
        let t = engine.currentTime().seconds
        return t.isFinite ? t : position
    }

    private func load() {
        guard let cur = current else { return }
        let item: AVPlayerItem
        if let file = downloads.localFile(for: cur.id) {
            // Exact times in the file, the same way the sound bit is cut out of it.
            item = AVPlayerItem(asset: AVURLAsset(url: file, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]))
            loadedIsStream = false
        } else if let remote = URL(string: cur.episode.audio.trimmed), remote.scheme?.hasPrefix("http") == true {
            item = AVPlayerItem(url: remote)
            loadedIsStream = true
            downloads.fetch(id: cur.id, audio: cur.episode.audio, auto: false)     // played from the internet, and fetched
        } else { problem = "This episode has no sound file."; isPlaying = false; return }

        let engine = self.engine ?? makeEngine()
        #if os(iOS)
        // A video podcast: only its sound, and it plays on with the screen off.
        engine.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        chain = nil
        #endif
        item.audioTimePitchAlgorithm = .timeDomain        // faster or slower, the voices keep their pitch
        watch(item)
        stalledSince = nil
        engine.replaceCurrentItem(with: item)
        loadedID = cur.id
        startAt = position > 0 ? position : nil
        isSeeking = false; seekTurn += 1
        wantsTheEnd = endOfShow.map { position >= $0 } ?? false
        loadArtwork()
        if map?.id != cur.id { map = nil }
        watchSilences()
        soundWishes()
        start()
    }

    // MARK: The sound itself: silences, loudness, clearer voices

    /// What Settings asks of the sound, put to work on what is loaded.
    private func soundWishes() {
        #if os(iOS)
        guard Engine.plays, let cur = current, loadedID == cur.id, let item = engine?.currentItem else { return }
        let s = store.data.settings, id = cur.id
        let known = map.flatMap { $0.id == id ? $0.map.level : nil }
        let want = SoundChain.Want(clear: s.clearVoices, level: s.sameLoudness, known: known)
        if let chain { chain.set(want) } else if want.clear || want.level {
            let made = SoundChain(want)
            chain = made
            Task {
                let track = try? await item.asset.loadTracks(withMediaType: .audio).first
                guard self.chain === made, self.engine?.currentItem === item else { return }
                // Not reached (a weak internet): the next change or load tries again.
                guard let track else { self.chain = nil; return }
                item.audioMix = SoundTap.mix(track, made)
            }
        }
        readSound()
        watchSilences()
        #endif
    }
    /// Reads the loaded episode's file through, once, when a wish needs it.
    private func readSound() {
        // The file went (removed, or fetched afresh): what was known of it goes too.
        if let map, map.id == current?.id, downloads.localFile(for: map.id) == nil { self.map = nil }
        if let id = unreadable, id != current?.id || downloads.localFile(for: id) == nil { unreadable = nil }
        guard Engine.plays, let id = current?.id, loadedID == id, map?.id != id, mapWork?.id != id, unreadable != id, store.data.settings.skipSilence || store.data.settings.sameLoudness,
              let file = downloads.localFile(for: id) else { return }
        mapWork?.task.cancel()
        mapWork = (id, Task {
            var found = await Task.detached(priority: .utility) { SoundReader.kept(id) }.value
            if found == nil, let made = await SoundReader.read(file) { found = made; LocalFile.write(made, to: SoundReader.url(id)) }
            guard !Task.isCancelled else { return }
            // One that cannot be read is not tried again and again, until its file is another one.
            if let found { self.map = (id, found) } else { self.unreadable = id }
            self.mapWork = nil
            self.soundWishes()
        })
    }
    /// Woken at every silence of the file that plays. (The internet's copy may hold other adverts: there nothing is jumped over.)
    private func watchSilences() {
        if let silenceWatch { engine?.removeTimeObserver(silenceWatch) }
        silenceWatch = nil
        guard store.data.settings.skipSilence, !loadedIsStream, let engine, let map, map.id == loadedID else { return }
        let times = map.map.starts.map { NSValue(time: CMTime(seconds: $0 + 0.01, preferredTimescale: 44_100)) }
        guard !times.isEmpty else { return }
        silenceWatch = engine.addBoundaryTimeObserver(forTimes: times, queue: .main) { [weak self] in MainActor.assumeIsolated { self?.jumpSilence() } }
    }
    private func jumpSilence() {
        guard isPlaying, !isListeningForComment, !isSeeking, startAt == nil, let engine, engine.timeControlStatus == .playing, let map, map.id == loadedID, !loadedIsStream,
              let to = map.map.target(at: engine.currentTime().seconds) else { return }
        jump(engine, to: to, exact: true)
    }

    private func start() {
        guard let engine, current != nil else { return }
        // His comment is still being recorded (he chose another episode meanwhile): the comment ends, and its
        // end starts the sound — never two changes of the sound session at once.
        if isListeningForComment { isPlaying = true; endComment(); return }
        problem = nil
        isInterrupted = false
        #if os(iOS)
        guard Sound.playbackNow() else {
            isPlaying = false
            problem = "The sound could not be started. Another app or a phone call may be using it."
            return
        }
        Permissions.askOnce(comment: store.data.settings.askComment)
        #endif
        // A sleep time that has passed while it was paused is over, not "now".
        if let end = sleepEndsAt, end <= Date() { sleepEndsAt = nil }
        isPlaying = true
        engine.volume = 1
        engine.defaultRate = Float(speed)
        engine.rate = Float(speed)
        lastSaved = Date()
        store.editEpisode(current?.id ?? "") { $0.lastPlayedAt = Date() }
        tellNowPlaying()
    }

    private func makeEngine() -> AVPlayer {
        let p = AVPlayer()
        p.automaticallyWaitsToMinimizeStalling = true
        p.allowsExternalPlayback = false
        ticker = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        flowWatch = p.observe(\.timeControlStatus) { [weak self] _, _ in Task { @MainActor in self?.flowChanged() } }
        engine = p
        return p
    }

    /// The sound from the internet has run dry, or flows again.
    private func flowChanged() {
        guard let engine, isPlaying, !isListeningForComment, loadedID != nil, loadedID == current?.id else { return }
        switch engine.timeControlStatus {
        case .waitingToPlayAtSpecifiedRate:
            guard loadedIsStream else { return }
            // Nothing is done for three seconds: a moment of filling up is normal (every start and every jump has one).
            stallTurn += 1
            stalledSince = stalledSince ?? Date()
            let mine = stallTurn
            Task {
                try? await Task.sleep(for: .seconds(3))
                guard self.stallTurn == mine, self.isPlaying, self.loadedIsStream, self.engine?.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
                if !self.switchToFile() { self.problem = Player.waitingForInternet }
            }
        case .playing:
            stallTurn += 1
            stalledSince = nil
            if problem == Player.waitingForInternet { problem = nil }
        default: break
        }
    }

    /// Stuck on the internet while the episode's file has arrived: carry on from the file, where it stands.
    @discardableResult
    private func switchToFile() -> Bool {
        guard let cur = current, isPlaying, !isListeningForComment, loadedIsStream, loadedID == cur.id, downloads.localFile(for: cur.id) != nil else { return false }
        // Only after a real stall of three seconds (or when the sound from the internet has given up).
        let stalled = engine?.timeControlStatus == .waitingToPlayAtSpecifiedRate && (stalledSince.map { Date().timeIntervalSince($0) >= 2.9 } ?? false)
        guard stalled || engine?.currentItem?.status == .failed else { return false }
        stalledSince = nil
        if !isSeeking, startAt == nil, let t = engine?.currentTime().seconds, t.isFinite, t > 0 { position = t }
        if problem == Player.waitingForInternet { problem = nil }
        load()
        return true
    }

    private func tick(_ t: Double) {
        guard t.isFinite, !isSeeking, startAt == nil, loadedID == current?.id, loadedID != nil else { return }
        if abs(position - t) > 0.05 { position = t }
        checkTails()
        if let end = sleepEndsAt, Date() >= end { sleepEndsAt = nil; pause(); return }
        if isPlaying, !wantsTheEnd, let end = endOfShow, t >= end { engine?.pause(); finished(); return }
        goOnFromFile()
        // Where he is, written down every half minute while it plays (and at every pause).
        if isPlaying, Date().timeIntervalSince(lastSaved) >= 30 { savePosition() }
    }

    private func watch(_ item: AVPlayerItem) {
        itemWatch?.invalidate()
        for w in watches { NotificationCenter.default.removeObserver(w) }
        watches = []
        itemWatch = item.observe(\.status) { [weak self] item, _ in
            Task { @MainActor in self?.statusChanged(item) }
        }
        let nc = NotificationCenter.default
        watches.append(nc.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.finished() }
        })
        watches.append(nc.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] n in
            let error = n.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
            MainActor.assumeIsolated { self?.broke(error) }
        })
    }

    private func statusChanged(_ item: AVPlayerItem) {
        guard item === engine?.currentItem, let cur = current, loadedID == cur.id else { return }
        switch item.status {
        case .readyToPlay:
            let d = item.duration.seconds
            if var at = startAt, let engine {
                startAt = nil
                // The opening was jumped over before the length was known, and this one is too short for that (a trailer).
                if beganAfterOpening, d.isFinite, d > 0, let cur = current {
                    let show = store.data.show(cur.show.id) ?? cur.show
                    at = ShowEnds.start(opening: show.skipStart, end: show.skipEnd, duration: d); position = at
                }
                // Once: a later load (the file takes over, a stall) goes on where he is.
                beganAfterOpening = false
                jump(engine, to: at)
            }
            for track in item.tracks where track.assetTrack?.mediaType == .video { track.isEnabled = false }
            if d.isFinite, d > 0, abs(d - duration) > 1 {
                duration = d
                store.editEpisode(cur.id) { $0.duration = d }
                tellNowPlaying()
            }
        case .failed: broke(item.error)
        default: break
        }
    }

    private func broke(_ error: Error?) {
        let was = isPlaying
        engine?.pause()
        isPlaying = false
        pausedAt = Date()
        savePosition()
        endTails()
        // The file on the iPhone cannot be opened: it goes, is fetched once more, and meanwhile it plays from the internet.
        if !loadedIsStream, let id = loadedID, id == current?.id, downloads.fetchAgainOnce(id, evenInUse: true) {
            if was { load() } else { loadedID = nil }
            return
        }
        let underlying = ((error as NSError?)?.userInfo[NSUnderlyingErrorKey] as? Error) ?? error
        let offline = [error, underlying].compactMap { $0 }.contains { Engine.isNoInternet($0) }
        let local = loadedID.flatMap { downloads.localFile(for: $0) } != nil
        problem = offline && !local ? "No internet. The episode plays when it is loaded or the internet is back." : "This episode could not be played."
        tellNowPlaying()
    }

    /// The episode played to its end: it is done, and the queue's next one starts.
    private func finished() {
        guard let cur = current, loadedID == cur.id else { return }
        store.editEpisode(cur.id) { $0.played = true; $0.position = 0; $0.lastPlayedAt = Date() }
        endTails()
        let length = duration > 0 ? duration : position
        // Its end was jumped over: a press right after is for the last half minute he heard.
        ended = (cur, !wantsTheEnd ? min(length, endOfShow ?? length) : length, Date(), loadedIsStream)
        pausedPosition = nil
        loadedID = nil
        let sleeps = sleepsAtEndOfEpisode
        sleepsAtEndOfEpisode = false
        if !sleeps, let next = store.data.queued.first {
            store.queueTake(next.id)
            play(next)
        } else {
            // It stays standing at its end, so that a press now still keeps the last half minute.
            // (Play starts it from the beginning: see `load`.)
            isPlaying = false
            pausedAt = Date()
            position = length
            tellNowPlaying()
        }
    }

    /// Another episode takes over: where he was in this one is written down first.
    private func leave() {
        guard loadedID != nil else { return }
        if isPlaying, !isSeeking, startAt == nil, let t = engine?.currentTime().seconds, t.isFinite { position = t }
        savePosition()
        engine?.pause()
        startAt = nil
        endTails()
        loadedID = nil
    }

    private func savePosition() {
        guard let cur = current, loadedID == cur.id else { return }
        let at = position, length = duration
        lastSaved = Date()
        store.editEpisode(cur.id) {
            $0.position = at; $0.lastPlayedAt = Date()
            if length > 0, abs($0.duration - length) > 1 { $0.duration = length }
        }
    }

    // MARK: The seconds after a press

    private func checkTails() {
        guard !tails.isEmpty else { return }
        let now = position
        let done = tails.filter { now >= $0.value || now < $0.value - 600 }
        guard !done.isEmpty else { return }
        for id in done.keys { tails[id] = nil }
        noteMaker.kick()
    }
    /// He paused, the episode ended or changed: what is kept so far is all there will be played — cut now.
    private func endTails() {
        guard !tails.isEmpty else { return }
        tails = [:]
        noteMaker.kick()
    }

    // MARK: The press

    /// Keeps the half minute before now and the seconds after as a note. The result shows through the store
    /// (a new note) and in `lastKeepMessage`.
    func keep(from source: KeepSource) {
        if Engine.isQuiet { say(current == nil ? Player.nothingPlaying : "Kept"); return }
        #if os(iOS)
        let now = Date()
        let outside = source != .button
        if let practice { practice(source == .remote ? .previous : .intent); say("It arrived. While you practise nothing is kept"); return }
        switch Press.kind(last: lastPress, now: now) {
        case .echo: return
        // Again within five seconds: the same note goes half a minute further back. (Unless he speaks his comment already: then it ends that.)
        case .further where !(isListeningForComment && recorder.hasHeard): if goFurther(now) { return }
        default: break
        }
        // A press while he speaks his comment ends the comment; it is not a second note.
        if isListeningForComment { endComment(); say("Kept"); return }

        // Which episode, and where in it. Right after an episode's end the press is for that episode's last part.
        var episode = current, at = livePosition, length = duration
        var streamed = loadedIsStream && loadedID != nil && loadedID == current?.id
        var isForEnded = false
        if let e = ended, Press.isForEnded(endedAt: e.at, now: now, positionInNext: loadedID == nil ? 0 : livePosition) {
            episode = e.episode; at = e.length; length = e.length; streamed = e.streamed; isForEnded = true
        }
        // From outside the app (headphones, watch, Lock Screen, Siri) only while it plays or was paused a
        // moment ago: an episode left paused yesterday is "Nothing is playing".
        let playingNow = isPlaying || (isInterrupted && resumeAfterInterruption)
        guard let cur = episode, isForEnded || Press.mayKeep(fromOutside: outside, playing: playingNow, pausedAt: pausedAt, now: now) else {
            say(Player.nothingPlaying)
            if outside { Task { await self.speakLine(Player.nothingPlaying) } }
            return
        }
        lastPress = now
        let settings = store.data.settings
        let part = Clip.window(pressedAt: at, before: settings.secondsBefore, after: settings.secondsAfter, duration: length)
        let show = store.data.show(cur.show.id) ?? cur.show
        var note = Note(showID: show.id, showTitle: show.title, episodeKey: cur.episode.key, episodeTitle: cur.episode.title, episodeDate: cur.episode.date,
                        from: part.from, to: part.to, language: WordsLanguage.tidy(show.language))
        // He hears it from the internet: how long that copy is goes with the note (the loaded file may differ).
        if streamed, length > 0 { note.streamedLength = length }
        // The note exists from this moment, whatever happens next.
        guard store.addNote(note) else {
            say("Not kept: this app needs its update first")
            if outside { Task { await self.speakLine("Not kept") } }
            return
        }
        noteMaker.adopt(note.id)
        noteMaker.onPressed?(note.id)
        lastNoteID = note.id; lastKeptSeconds = settings.secondsBefore; furtherLine = nil
        settle(note.id)
        buzz()
        // The sound bit is cut out of the episode's file: make sure it comes.
        if downloads.localFile(for: cur.id) == nil { downloads.fetch(id: cur.id, audio: cur.episode.audio, auto: false) }
        let playing = isPlaying && !isInterrupted && loadedID != nil && loadedID == current?.id
        if playing, !isForEnded { tails[note.id] = part.to }
        say("Kept")
        Task { await self.afterPress(note.id, wasPlaying: playing) }
        #else
        say(Player.nothingPlaying)
        #endif
    }

    #if os(iOS)
    /// The second press: false when there is no note it could belong to (then it is a new one).
    private func goFurther(_ now: Date) -> Bool {
        guard let id = lastNoteID, let note = store.data.note(id), note.state == .waitingForSound, note.clipFile.isEmpty else { return false }
        lastPress = now
        var went = false
        store.fillNote(id) { went = $0.goFurtherBack(Press.further) }
        if went { lastKeptSeconds += Press.further; settle(id) }
        buzz()
        let line = went ? ListenText.kept(last: lastKeptSeconds) : "Kept. It goes no further back."
        say(line)
        // The voice says it after "Kept"; while the microphone listens it only buzzes, and the voice says it afterwards.
        if isAfterPress { furtherLine = line } else { Task { await self.speakLine(line) } }
        return true
    }
    /// For a few seconds the note may still grow, so its sound is not cut yet.
    private func settle(_ id: String) {
        settling = id
        let mine = lastPress
        let hold = BackgroundHold("Keeping a note")
        Task {
            try? await Task.sleep(for: .seconds(Press.gap + 0.3))
            if self.lastPress == mine { self.settling = nil }
            self.noteMaker.kick()
            hold.end()
        }
    }
    /// A short buzz: the note is kept. With the iPhone in the pocket only the older kind of buzz is felt.
    private func buzz() {
        guard store.data.settings.buzz else { return }
        recorder.ignoreBuzz()
        if Engine.isInFront { UINotificationFeedbackGenerator().notificationOccurred(.success) } else { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    }
    #endif

    private func say(_ line: String) {
        lastKeepMessage = line
        messageTurn += 1
        let mine = messageTurn
        Task {
            try? await Task.sleep(for: .seconds(3))
            if self.messageTurn == mine { self.lastKeepMessage = nil }
        }
    }

    #if os(iOS)
    /// After the note is safe: the voice says "Kept", then the podcast pauses for his spoken comment and carries
    /// on exactly where it paused. The order matters:
    ///  1. "Kept" is said over the podcast, which only gets quieter (same sound session, no switch).
    ///  2. The podcast pauses. Only now the session becomes play-and-record (a Bluetooth headset changes its
    ///     kind of link here) and the microphone listens.
    ///  3. The recording stops; the session goes back to `.playback`; only then the podcast carries on.
    private func afterPress(_ noteID: String, wasPlaying: Bool) async {
        // iOS keeps the app awake until this is through, also when the podcast is paused and the iPhone locked.
        let hold = BackgroundHold("Keeping a note")
        isAfterPress = true
        defer { hold.end(); isAfterPress = false; noteMaker.kick() }
        // Siri or a phone call holds the sound: the note is kept without a voice and without a comment.
        guard !isInterrupted else { return }
        let settings = store.data.settings
        // Nothing of ours is sounding: the voice speaks over whatever else he hears, and lets go of the sound after.
        func letGo() { engine?.volume = 1; if !wasPlaying, !isPlaying, !isListeningForComment { Sound.doneSpeakingOver() } }
        if settings.sayKept {
            if wasPlaying { engine?.volume = 0.25 } else { Sound.speakOverNow() }
            await speaker.say("Kept")
            while let more = furtherLine { furtherLine = nil; await speaker.say(more) }
        }
        let inFront = Engine.isInFront
        // iOS said no to the microphone from a locked iPhone before: the podcast is not paused for nothing again.
        // On the kitchen speaker the microphone would pull the sound back to the iPhone: the note is kept without a comment.
        guard settings.askComment, speakerName == nil, !isInterrupted, inFront || !recordRefused, await microphoneAllowed(noteID) else { letGo(); return }
        // He paused, or changed the episode, while "Kept" was said.
        guard !isListeningForComment, isPlaying == wasPlaying else { letGo(); return }

        isListeningForComment = true
        recorder.ready()
        let wasPrivate = Sound.isPrivate
        let loaded = loadedID
        ownRouteChangeUntil = .distantFuture
        engine?.pause()                    // `isPlaying` stays as it was: it says what happens after the comment
        if !isSeeking, startAt == nil, loaded != nil, loaded == current?.id, let t = engine?.currentTime().seconds, t.isFinite { position = t }
        tellNowPlaying()

        var result = CommentRecorder.Result.refused
        let making = NoteMaker.commentInTheMaking(noteID)
        if await Sound.record() { result = await recorder.record(to: making, patience: inFront ? 2.5 : 0.7) }
        if result == .heard {
            // Whole: under its finished name in one step, where the note maker finds it (also after a restart).
            let done = NoteMaker.commentFinished(noteID)
            try? FileManager.default.removeItem(at: done)
            if (try? FileManager.default.moveItem(at: making, to: done)) == nil { try? FileManager.default.removeItem(at: making) }
        }
        // A phone call or Siri took the sound meanwhile: leave the session alone; the next play sets it right.
        let back = isInterrupted ? false : await Sound.playback()
        // A headset needs a moment to change back to its listening link; until then iOS may name the
        // loudspeaker. Only when it has not come back after two seconds the headphones are really gone.
        if back, wasPrivate {
            var waited = 0
            while !Sound.isPrivate, waited < 20, !isInterrupted { try? await Task.sleep(for: .milliseconds(100)); waited += 1 }
        }
        ownRouteChangeUntil = Date().addingTimeInterval(2)
        engine?.volume = 1
        isListeningForComment = false

        // Carry on exactly where it paused — unless he pressed pause meanwhile, a call came in, or the
        // headphones are gone (never suddenly out of the loudspeaker).
        let headphonesLeft = wasPrivate && !Sound.isPrivate
        if isPlaying, back, !isInterrupted, !headphonesLeft, let cur = current {
            if loadedID == cur.id, loaded == loadedID, engine?.currentItem?.status != .failed {
                engine?.defaultRate = Float(speed)
                engine?.rate = Float(speed)
            } else { resume() }        // he chose another episode, or pressed play on one that was not loaded
        } else {
            isPlaying = false
            pausedAt = Date()
            pausedPosition = position
            savePosition()
            endTails()
        }
        tellNowPlaying()

        // He pressed again while the microphone listened: said now.
        if let more = furtherLine { furtherLine = nil; await speakLine(more) }

        // The microphone did not start. The podcast is playing again already; now he is told, and the note says
        // it once, so that he knows why there is no comment.
        if result == .refused, !isInterrupted {
            if !inFront {
                recordRefused = true
                store.fillNote(noteID) { if $0.comment.trimmed.isEmpty { $0.setWords(state: $0.state, comment: NoteWords.lockedNoRecording) } }
            }
            await speakLine("No comment recorded")
        }
        if !wasPlaying, !isPlaying { Sound.doneSpeakingOver() }
    }

    private func endComment() { recorder.stop() }

    /// May the microphone be used? Asked only with the app on the screen. Refused: said on one note, once.
    private func microphoneAllowed(_ noteID: String) async -> Bool {
        switch Permissions.microphone {
        case .allowed: return true
        case .notAsked: return Engine.isInFront ? await Permissions.askMicrophone() : false
        case .refused:
            let key = "saidMicrophoneOff"
            if !UserDefaults.standard.bool(forKey: key) {
                UserDefaults.standard.set(true, forKey: key)
                store.fillNote(noteID) { $0.setWords(state: $0.state, comment: NoteWords.microphoneOff) }
            }
            return false
        }
    }

    /// One line aloud ("Nothing is playing", "Not kept", "No comment recorded"): over the podcast, which only
    /// gets quieter; or, when nothing of ours plays, over whatever else he listens to — that is never stopped.
    private func speakLine(_ line: String) async {
        guard !isInterrupted, !isListeningForComment, store.data.settings.sayKept else { return }
        let ours = isPlaying && (engine?.rate ?? 0) > 0
        if ours { engine?.volume = 0.25 } else { Sound.speakOverNow() }
        await speaker.say(line)
        if isListeningForComment { return }
        if ours { engine?.volume = 1 } else if !isPlaying { Sound.doneSpeakingOver() }
    }

    // MARK: The sound session: phone calls, headphones, the screen going dark

    private func setUpSession() {
        // Only the kind of sound is said here; the session becomes active at the first play, so that starting
        // the app does not stop the music of another app.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
        speakerName = Sound.speakerName
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let kind = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated { self?.interrupted(kind, mayResume: options.contains(.shouldResume)) }
        }
        nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            let reason = (n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            MainActor.assumeIsolated { self?.routeChanged(reason) }
        }
        // In front again: the microphone may be asked for again.
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recordRefused = false }
        }
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.isPlaying, !self.isSeeking, self.startAt == nil, !self.isListeningForComment, let t = self.engine?.currentTime().seconds, t.isFinite, self.loadedID == self.current?.id { self.position = t }
                    self.savePosition()
                }
            }
        }
    }

    private func interrupted(_ kind: AVAudioSession.InterruptionType?, mayResume: Bool) {
        switch kind {
        case .began:
            guard !isInterrupted else { return }
            isInterrupted = true
            resumeAfterInterruption = isPlaying
            if isListeningForComment { endComment() }          // `afterPress` sees `isInterrupted` and stays quiet
            // iOS has stopped the sound already; the rest follows.
            if !isSeeking, startAt == nil, !isListeningForComment, let t = engine?.currentTime().seconds, t.isFinite, loadedID == current?.id { position = t }
            engine?.pause()
            isPlaying = false
            pausedAt = Date()
            pausedPosition = position
            savePosition()
            endTails()
            tellNowPlaying()
        case .ended:
            guard isInterrupted else { return }
            isInterrupted = false
            if resumeAfterInterruption, mayResume, !isListeningForComment { resume() }
            resumeAfterInterruption = false
        default: break
        }
    }

    private func routeChanged(_ reason: AVAudioSession.RouteChangeReason?) {
        speakerName = Sound.speakerName
        // The headphones left (pulled out, switched off, out of reach): pause, never play on out loud.
        guard reason == .oldDeviceUnavailable, Date() > ownRouteChangeUntil, !isListeningForComment, isPlaying else { return }
        pause()
    }

    // MARK: Lock Screen, headphones, watch, car

    /// What the buttons outside the app do.
    ///  • play / pause / the headphones' single press: play and pause.
    ///  • "next track" — AirPods double press, the Garmin's skip button, the car's ⏭: jump ahead.
    ///  • "previous track" — AirPods triple press, the Garmin's back button, the car's ⏮: KEEP A NOTE.
    ///    (Settings can swap these two: `doubleKeeps`.)
    ///  • skip back / ahead, as long as Settings says: these are what the Lock Screen and Control Centre draw beside play/pause
    ///    (when an app offers both skips and tracks, iOS draws the skips). The time line can be dragged.
    ///  • "bookmark" (some car screens and accessories): keep a note.
    private func setUpRemote() {
        let c = MPRemoteCommandCenter.shared()
        func on(_ command: MPRemoteCommand, _ body: @escaping @MainActor (Player, MPRemoteCommandEvent) -> Void) {
            command.isEnabled = true
            command.addTarget { [weak self] event in
                guard let self else { return .commandFailed }
                Task { @MainActor in
                    // While he practises, a button only shows that it arrived.
                    if let practice = self.practice {
                        if command === c.nextTrackCommand { practice(.next) } else if command === c.previousTrackCommand { practice(.previous) }
                        else if command === c.bookmarkCommand { practice(.intent) }
                        else if command === c.togglePlayPauseCommand || command === c.pauseCommand || command === c.playCommand { practice(.single) }
                        return
                    }
                    body(self, event)
                }
                return .success
            }
        }
        on(c.playCommand) { p, _ in if !p.isPlaying || p.isListeningForComment { p.resume() } }
        on(c.pauseCommand) { p, _ in p.pause() }
        on(c.togglePlayPauseCommand) { p, _ in p.toggle() }
        on(c.changePlaybackPositionCommand) { p, e in if let e = e as? MPChangePlaybackPositionCommandEvent { p.seek(to: e.positionTime) } }
        on(c.nextTrackCommand) { p, _ in p.press(.next) }
        on(c.previousTrackCommand) { p, _ in p.press(.previous) }
        setRemoteJumps()
        on(c.skipForwardCommand) { p, e in if let i = (e as? MPSkipIntervalCommandEvent)?.interval, i > 0 { p.jump(by: i) } else { p.jumpAhead() } }
        on(c.skipBackwardCommand) { p, e in if let i = (e as? MPSkipIntervalCommandEvent)?.interval, i > 0 { p.jump(by: -i) } else { p.jumpBack() } }
        c.bookmarkCommand.localizedTitle = "Keep"
        on(c.bookmarkCommand) { p, _ in p.keep(from: .remote) }
        for off in [c.seekForwardCommand, c.seekBackwardCommand, c.changePlaybackRateCommand, c.likeCommand, c.dislikeCommand, c.ratingCommand] { off.isEnabled = false }
    }

    private func press(_ button: Press.Button) {
        if Press.keeps(button, doubleKeeps: store.data.settings.doubleKeeps) { keep(from: .remote) } else { jumpAhead() }
    }
    /// The Lock Screen draws the numbers of Settings.
    private func setRemoteJumps() {
        let c = MPRemoteCommandCenter.shared(), s = store.data.settings
        let ahead = [NSNumber(value: s.jumpAhead)], back = [NSNumber(value: s.jumpBack)]
        if c.skipForwardCommand.preferredIntervals != ahead { c.skipForwardCommand.preferredIntervals = ahead }
        if c.skipBackwardCommand.preferredIntervals != back { c.skipBackwardCommand.preferredIntervals = back }
    }
    /// The practice page has closed: the Lock Screen shows the episode again.
    func practiceEnded() { practice = nil; tellNowPlaying() }

    /// What the Lock Screen shows: the episode, the show, its picture, where he is and how fast.
    private func tellNowPlaying() {
        guard let cur = current else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        let moving = isPlaying && !isListeningForComment && !isInterrupted
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: cur.episode.title,
            MPMediaItemPropertyArtist: cur.show.title,
            MPMediaItemPropertyAlbumTitle: cur.show.title,
            MPMediaItemPropertyMediaType: MPMediaType.podcast.rawValue,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: livePosition,
            MPNowPlayingInfoPropertyPlaybackRate: moving ? speed : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: speed,
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork, artwork.address == cur.show.artwork { info[MPMediaItemPropertyArtwork] = artwork.picture }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// The show's picture for the Lock Screen: kept on the iPhone after the first time.
    private func loadArtwork() {
        guard let cur = current, artwork?.address != cur.show.artwork else { return }
        artwork = nil
        let address = cur.show.artwork
        guard let url = URL(string: address), url.scheme?.hasPrefix("http") == true else { return }
        Task {
            let picture = await Task.detached(priority: .utility) { () -> MPMediaItemArtwork? in
                let kept = Engine.folder("Artwork").appendingPathComponent(Engine.fileKey(address))
                var data = try? Data(contentsOf: kept)
                if data == nil, let fetched = try? await URLSession.shared.data(from: url).0, UIImage(data: fetched) != nil {
                    try? fetched.write(to: kept, options: .atomic)
                    data = fetched
                }
                guard let data, let image = UIImage(data: data) else { return nil }
                return Player.picture(image)
            }.value
            guard let picture, self.current?.show.artwork == address else { return }
            self.artwork = (address, picture)
            self.tellNowPlaying()
        }
    }
    /// Made away from the screen's thread on purpose: iOS asks for the picture from a thread of its own.
    private nonisolated static func picture(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
    #else
    private func tellNowPlaying() {}
    private func loadArtwork() {}
    private func endComment() {}
    #endif
}
