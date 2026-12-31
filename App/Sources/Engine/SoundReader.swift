import Foundation
import AVFoundation
import PodcastCore

/// Reads an episode's file through once, faster than it plays: how loud its speech is and where its silences are.
/// The answer is kept on this device beside the file (`Sound maps`).
enum SoundReader {
    private static var folder: URL { Engine.folder("Sound maps") }
    static func url(_ episodeID: String) -> URL { folder.appendingPathComponent(Engine.fileKey(episodeID) + ".json") }

    static func kept(_ episodeID: String) -> SoundMap? {
        LocalFile.read(SoundMap.self, url(episodeID)).flatMap { $0.version == SoundMap.currentVersion ? $0 : nil }
    }
    static func forget(_ episodeID: String) { try? FileManager.default.removeItem(at: url(episodeID)) }

    /// nil when the file cannot be read, or when the work was called off.
    static func read(_ file: URL) async -> SoundMap? {
        // The same exact times the player and the sound bits use.
        let asset = AVURLAsset(url: file, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first, let length = try? await asset.load(.duration).seconds, length.isFinite, length > 0,
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        let box = Box(reader: reader, output: output)
        let work = Task.detached(priority: .utility) { box.levels() }
        guard let levels = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() }) else { return nil }
        let speech = Silences.speechLevel(levels)
        return SoundMap(level: speech, length: length, skips: speech.map { Silences.skips(levels, step: step, speech: $0) } ?? [])
    }
    private static let rate = 8000.0, step = 0.02

    /// Used on one background thread only.
    private final class Box: @unchecked Sendable {
        let reader: AVAssetReader, output: AVAssetReaderOutput
        init(reader: AVAssetReader, output: AVAssetReaderOutput) { self.reader = reader; self.output = output }
        /// The loudness of every fiftieth of a second.
        func levels() -> [Float]? {
            guard reader.startReading() else { return nil }
            let window = Int(rate * step)
            var out: [Float] = [], sum = 0.0, n = 0
            while let buffer = output.copyNextSampleBuffer() {
                if Task.isCancelled { reader.cancelReading(); return nil }
                guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
                // A gap in the file: filled up, so that the times stay right.
                let at = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
                // Ten minutes of nothing: the file's times are damaged.
                if at.isFinite, at - Double(out.count) * step > 600 { reader.cancelReading(); return nil }
                if at.isFinite, at - Double(out.count) * step > 0.1 { sum = 0; n = 0; while Double(out.count + 1) * step <= at { out.append(-120) } }
                let bytes = CMBlockBufferGetDataLength(block)
                var samples = [Int16](repeating: 0, count: bytes / 2)
                guard samples.withUnsafeMutableBytes({ CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: (bytes / 2) * 2, destination: $0.baseAddress!) }) == noErr else { return nil }
                for s in samples {
                    let x = Double(s) / 32768
                    sum += x * x; n += 1
                    if n == window { let p = sum / Double(n); out.append(p > 0.000_000_000_001 ? Float(10 * log10(p)) : -120); sum = 0; n = 0 }
                }
            }
            return reader.status == .completed ? out : nil
        }
    }
}
