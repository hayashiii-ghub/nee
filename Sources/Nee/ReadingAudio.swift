import Accelerate
import AVFoundation

enum ReadingAudio {
    static func pcm16(_ data: Data, sampleRate: Double) throws -> AVAudioPCMBuffer {
        let count = data.count / 2
        guard count > 0, data.count.isMultiple(of: 2), let capacity = AVAudioFrameCount(exactly: count),
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)
        else { throw CocoaError(.fileReadCorruptFile) }
        buffer.frameLength = capacity
        let output = buffer.floatChannelData![0]
        data.withUnsafeBytes { bytes in
            let input = bytes.bindMemory(to: Int16.self)
            vDSP_vflt16(input.baseAddress!, 1, output, 1, vDSP_Length(count))
        }
        // Time stretching can raise individual peaks above the worker's full scale.
        var scale: Float = 0.78 / 32768
        vDSP_vsmul(output, 1, &scale, output, 1, vDSP_Length(count))
        shortenPauses(buffer)
        return buffer
    }

    // Only remove the middle of sustained quiet. Leave the low-level consonants on both sides intact.
    private static func shortenPauses(_ buffer: AVAudioPCMBuffer) {
        let samples = buffer.floatChannelData![0]
        let count = Int(buffer.frameLength)
        let framesPerMS = Int(buffer.format.sampleRate / 1000)
        let step = 5 * framesPerMS
        var quietStart = 0
        var read = 0
        var written = 0
        func keep(until end: Int) {
            let length = end - read
            if written < read {
                memmove(samples + written, samples + read, length * MemoryLayout<Float>.stride)
            }
            written += length
        }
        for offset in stride(from: 0, to: count, by: step) {
            let n = min(step, count - offset)
            var peak: Float = 0
            vDSP_maxmgv(samples + offset, 1, &peak, vDSP_Length(n))
            guard peak >= 0.002 else { continue }
            let before = quietStart == 0 ? 0 : 80 * framesPerMS
            let after = (quietStart == 0 ? 60 : 80) * framesPerMS
            if offset - quietStart > before + after {
                keep(until: quietStart + before)
                read = offset - after
            }
            quietStart = offset + n
        }
        keep(until: min(count, quietStart + 160 * framesPerMS))
        buffer.frameLength = AVAudioFrameCount(written)
    }
}
