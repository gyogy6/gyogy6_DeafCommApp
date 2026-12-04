import Foundation
import AVFoundation

@MainActor
final class AlarmPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var configured = false

    func play(times: Int = 3) {
        AudioSessionManager.activate()
        if !configured {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            configured = true
        }
        guard let buffer = Self.makeBuffer(format: format, times: times) else { return }
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            return
        }
        player.stop()
        player.volume = 1
        player.scheduleBuffer(buffer, at: nil, options: [])
        player.play()
    }

    func stop() {
        player.stop()
    }

    private static func makeBuffer(format: AVAudioFormat, times: Int) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let beep = 0.9, gap = 0.35, step = 0.15
        let total = AVAudioFrameCount(Double(times) * (beep + gap) * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: total),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = total

        var phase = 0.0
        for i in 0..<Int(total) {
            let t = Double(i) / sampleRate
            let local = t.truncatingRemainder(dividingBy: beep + gap)
            var value = 0.0
            if local < beep {
                let freq = Int(local / step) % 2 == 0 ? 1000.0 : 1500.0
                phase += 2 * Double.pi * freq / sampleRate
                let envelope = min(1, local / 0.01, (beep - local) / 0.01)
                value = (sin(phase) + 0.3 * sin(3 * phase)) * 0.7 * envelope
            }
            channel[i] = Float(value)
        }
        return buffer
    }
}
