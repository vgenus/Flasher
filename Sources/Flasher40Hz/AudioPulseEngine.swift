import AVFoundation
import Darwin
import Flasher40HzCore
import Foundation
import os

/// Real-time `AVAudioEngine` generator that emits 40 Hz auditory pulses (1 ms every 25 ms)
/// onset-synchronized with the Metal VSync visual flicker via the shared `mach_absolute_time` clock.
final class AudioPulseEngine {
    private struct RenderState {
        var style: AudioPulseStyle = .studyClick
        var gain: Float = 0.0
        var presentationLatency: Double = 0.0
        var sampleRate: Double = 48_000.0
    }

    private let stateLock = OSAllocatedUnfairLock(initialState: RenderState())
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var configChangeObserver: NSObjectProtocol?
    private var isRunning: Bool = false

    private static let machToSeconds: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return (Double(info.numer) / Double(info.denom)) / 1_000_000_000.0
    }()

    deinit {
        stop()
    }

    func start(style: AudioPulseStyle, volume: Double) {
        updateParameters(style: style, volume: volume)
        guard !isRunning else { return }
        setupAndStartEngine()
    }

    func updateParameters(style: AudioPulseStyle, volume: Double) {
        // Perceptual loudness curve so lower slider positions are gentle and easy to control,
        // capped at 0.75 full-scale to prevent harsh DAC clipping on rectangular pulses.
        let clamped = min(max(volume, 0.0), 1.0)
        let gain = Float(clamped * clamped * 0.75)

        stateLock.withLock { state in
            state.style = style
            state.gain = gain
        }
    }

    func stop() {
        isRunning = false
        if let observer = configChangeObserver {
            NotificationCenter.default.removeObserver(observer)
            configChangeObserver = nil
        }
        engine?.stop()
        if let node = sourceNode {
            engine?.detach(node)
        }
        sourceNode = nil
        engine = nil
    }

    private func setupAndStartEngine() {
        stop()

        let newEngine = AVAudioEngine()
        let outputNode = newEngine.outputNode
        let hwFormat = outputNode.outputFormat(forBus: 0)
        let sampleRate = hwFormat.sampleRate > 0 ? hwFormat.sampleRate : 48_000.0
        let channelCount = max(1, hwFormat.channelCount)
        let presentationLatency = outputNode.presentationLatency

        guard let renderFormat = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: channelCount
        ) else {
            return
        }

        stateLock.withLock { state in
            state.sampleRate = sampleRate
            state.presentationLatency = presentationLatency
        }

        let lock = self.stateLock
        let machScale = Self.machToSeconds

        let node = AVAudioSourceNode(format: renderFormat) { _, timestamp, frameCount, audioBufferList -> OSStatus in
            let state = lock.withLock { $0 }
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)

            // Convert CoreAudio host time to the same CACurrentMediaTime() seconds used by CADisplayLink,
            // and add downstream DAC/speaker presentationLatency so acoustic onset lands at t = k * 0.025 s.
            let bufferStartSec = Double(timestamp.pointee.mHostTime) * machScale + state.presentationLatency
            let invSampleRate = 1.0 / state.sampleRate
            let style = state.style
            let gain = state.gain

            let frames = Int(frameCount)
            for frame in 0..<frames {
                let sampleTime = bufferStartSec + Double(frame) * invSampleRate
                let value = AudioPulseSynthesizer.sample(
                    at: sampleTime,
                    style: style,
                    gain: gain
                )
                for buffer in ablPointer {
                    guard let mData = buffer.mData else { continue }
                    let ptr = mData.assumingMemoryBound(to: Float.self)
                    ptr[frame] = value
                }
            }
            return noErr
        }

        newEngine.attach(node)
        newEngine.connect(node, to: newEngine.mainMixerNode, format: renderFormat)
        newEngine.connect(newEngine.mainMixerNode, to: outputNode, format: renderFormat)

        do {
            try newEngine.start()
            self.engine = newEngine
            self.sourceNode = node
            self.isRunning = true

            // Restart cleanly if the user switches audio output device (e.g., plugs in headphones)
            self.configChangeObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: newEngine,
                queue: .main
            ) { [weak self] _ in
                guard let self = self, self.isRunning else { return }
                self.setupAndStartEngine()
            }
        } catch {
            // Audio hardware unavailable; keep visual flicker unaffected
            self.engine = nil
            self.sourceNode = nil
            self.isRunning = false
        }
    }
}
