import Foundation
import AVFoundation
import PodcastCore

/// Cuts the kept part out of an episode's audio file into a small file (m4a, one channel, about 40 kbit/s:
/// 45 seconds are about 230 KB).
enum ClipCutter {
    enum Problem: Error { case noSound, tooShort, reading, writing }

    /// How long a finished sound file is, in seconds; 0 when it cannot be read.
    static func length(_ file: URL) async -> Double {
        let d = (try? await AVURLAsset(url: file).load(.duration).seconds) ?? 0
        return d.isFinite ? d : 0
    }

    /// Writes `dest` (which must not exist). Gives back the part that was really cut — the file may be shorter
    /// than the feed said — and how long the whole file is.
    static func cut(_ source: URL, from: Double, to: Double, into dest: URL) async throws -> (from: Double, to: Double, length: Double) {
        // Exact times also in an mp3 whose bit rate changes.
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw Problem.noSound }
        let length = try await asset.load(.duration).seconds
        let end = length.isFinite && length > 0 ? min(to, length) : to
        let start = max(0, min(from, end))
        guard end - start >= 0.5 else { throw Problem.tooShort }

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 44_100), end: CMTime(seconds: end, preferredTimescale: 44_100))
        let output = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw Problem.reading }
        reader.add(output)

        try? FileManager.default.removeItem(at: dest)
        let writer = try AVAssetWriter(outputURL: dest, fileType: .m4a)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 40_000])
        input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else { throw Problem.writing }
        writer.add(input)

        let box = Box(reader: reader, output: output, writer: writer, input: input)
        do {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                DispatchQueue.global(qos: .utility).async {
                    do { try box.copy(); c.resume() } catch { c.resume(throwing: error) }
                }
            }
            await writer.finishWriting()
            guard writer.status == .completed else { throw Problem.writing }
        } catch {
            reader.cancelReading()
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: dest)
            throw error
        }
        return (start, end, length.isFinite ? length : 0)
    }

    /// The reader and the writer, used on one background thread only.
    private final class Box: @unchecked Sendable {
        let reader: AVAssetReader, output: AVAssetReaderOutput, writer: AVAssetWriter, input: AVAssetWriterInput
        init(reader: AVAssetReader, output: AVAssetReaderOutput, writer: AVAssetWriter, input: AVAssetWriterInput) {
            self.reader = reader; self.output = output; self.writer = writer; self.input = input
        }
        func copy() throws {
            guard reader.startReading() else { throw Problem.reading }
            guard let first = output.copyNextSampleBuffer() else { throw Problem.reading }
            guard writer.startWriting() else { throw Problem.writing }
            // The sound bit starts at its own zero, wherever in the episode it was.
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(first))
            var next: CMSampleBuffer? = first
            while let buffer = next {
                var waited = 0
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing, waited < 5000 else { throw Problem.writing }
                    usleep(2000); waited += 1
                }
                guard input.append(buffer) else { throw Problem.writing }
                next = output.copyNextSampleBuffer()
            }
            guard reader.status == .completed else { throw Problem.reading }
            input.markAsFinished()
        }
    }
}

/// Small file jobs that may touch the iCloud folder, so they never run on the screen's thread.
enum Files {
    /// The file is there and its content is on this device (not only its name, waiting in iCloud).
    static func isHere(_ url: URL?) async -> Bool {
        guard let url else { return false }
        return await Task.detached(priority: .userInitiated) { FileManager.default.fileExists(atPath: url.path) && Copies.isOnDevice(url) }.value
    }
    /// The file exists, on this device or still in iCloud.
    static func exists(_ url: URL?) async -> Bool {
        guard let url else { return false }
        return await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            return fm.fileExists(atPath: url.path) || fm.fileExists(atPath: url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud").path)
        }.value
    }
    /// A finished file goes to its place in one step, so a half-written one is never seen there. One that is
    /// there already stays (written once, never rewritten).
    static func moveIntoPlace(_ made: URL, _ dest: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: made); return }
            if dest.path.contains("Mobile Documents") { try fm.setUbiquitous(true, itemAt: made, destinationURL: dest) }
            else { try fm.moveItem(at: made, to: dest) }
        }.value
    }
    static func remove(_ url: URL) { DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: url) } }
}
