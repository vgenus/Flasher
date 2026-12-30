import Foundation

/// Audio pulse waveform options for 40 Hz auditory GENUS.
public enum AudioPulseStyle: String, CaseIterable, Identifiable, Codable {
    /// Chan et al. (2022) exact protocol: 1 ms rectangular pulse every 25 ms (4% duty cycle, 24 ms ISI),
    /// AC-coupled (zero DC mean) and onset-aligned with the visual ON transition.
    case studyClick = "studyClick"
    /// Gentler 1 ms 1 kHz Hann-windowed tone burst every 25 ms, onset-aligned with visual ON.
    case softTone = "softTone"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .studyClick: return "1 ms Click (Study)"
        case .softTone: return "1 ms Soft Tone"
        }
    }
}

/// Pure, real-time-safe sample synthesis for 40 Hz auditory pulses onset-aligned to `t = k * 0.025 s`.
public enum AudioPulseSynthesizer {
    /// 40 Hz period in seconds (25 ms).
    public static let periodSeconds: Double = 1.0 / kTargetFlickerHz // 0.025 s
    /// Pulse duration in seconds (1 ms = 4% duty cycle, matching Chan et al. 2022).
    public static let pulseDurationSeconds: Double = 0.001
    /// Duty cycle fraction (0.04).
    public static let dutyCycle: Double = pulseDurationSeconds / periodSeconds

    /// Compute the normalized audio sample in [-1, 1] at presentation time `presentationTimeSeconds`
    /// on the shared `CACurrentMediaTime()` / `mach_absolute_time()` timeline.
    @inline(__always)
    public static func sample(
        at presentationTimeSeconds: Double,
        style: AudioPulseStyle,
        gain: Float
    ) -> Float {
        guard gain > 0 else { return 0 }

        var phase = presentationTimeSeconds.truncatingRemainder(dividingBy: periodSeconds)
        if phase < 0 {
            phase += periodSeconds
        }

        switch style {
        case .studyClick:
            // Zero-mean (AC-coupled) 1 ms rectangular pulse:
            // +0.96 during [0, 1 ms), -0.04 during [1 ms, 25 ms) -> exact 0.0 DC average.
            let raw: Float = (phase < pulseDurationSeconds)
                ? Float(1.0 - dutyCycle)
                : Float(-dutyCycle)
            return raw * gain

        case .softTone:
            guard phase < pulseDurationSeconds else { return 0 }
            // 1 kHz carrier inside a 1 ms Hann window (1 full carrier cycle, smooth zero crossings)
            let u = phase / pulseDurationSeconds // [0, 1)
            let window = 0.5 * (1.0 - cos(2.0 * Double.pi * u))
            let carrier = sin(2.0 * Double.pi * 1000.0 * phase)
            return Float(window * carrier) * gain
        }
    }
}
