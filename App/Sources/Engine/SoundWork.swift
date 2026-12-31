#if os(iOS)
import Foundation
import AVFoundation
import MediaToolbox
import PodcastCore

/// Puts `SoundChain` into the way of an episode's sound (also of one that comes from the internet).
enum SoundTap {
    /// nil when iOS does not give a tap: the episode then plays as it is.
    static func mix(_ track: AVAssetTrack, _ chain: SoundChain) -> AVAudioMix? {
        var calls = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passRetained(chain).toOpaque(),
            init: { _, info, storage in storage.pointee = info },
            finalize: { tap in Unmanaged<SoundChain>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release() },
            prepare: { tap, _, format in
                let f = format.pointee, chain = Unmanaged<SoundChain>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                // Only the kind of sound the chain can read; anything else goes through untouched.
                let fits = f.mFormatID == kAudioFormatLinearPCM && f.mFormatFlags & kAudioFormatFlagIsFloat != 0 && f.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0 && f.mBitsPerChannel == 32
                chain.prepare(rate: f.mSampleRate, channels: fits ? Int(f.mChannelsPerFrame) : 0)
            },
            unprepare: { _ in },
            process: { tap, frames, _, buffers, framesOut, flagsOut in
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, nil, framesOut) == noErr else { return }
                let chain = Unmanaged<SoundChain>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                let list = UnsafeMutableAudioBufferListPointer(buffers)
                guard list.count <= SoundChain.mostChannels else { return }
                var count = Int(framesOut.pointee)
                for (i, b) in list.enumerated() {
                    guard let data = b.mData, b.mNumberChannels == 1 else { return }
                    count = min(count, Int(b.mDataByteSize) / MemoryLayout<Float>.size)
                    chain.lanes[i] = data.assumingMemoryBound(to: Float.self)
                }
                chain.process(frames: count, lanes: list.count)
            })
        var tap: MTAudioProcessingTap?
        guard MTAudioProcessingTapCreate(kCFAllocatorDefault, &calls, kMTAudioProcessingTapCreationFlag_PreEffects, &tap) == noErr, let tap else {
            calls.clientInfo.map { Unmanaged<SoundChain>.fromOpaque($0).release() }
            return nil
        }
        let input = AVMutableAudioMixInputParameters(track: track)
        input.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [input]
        return mix
    }
}
#endif
