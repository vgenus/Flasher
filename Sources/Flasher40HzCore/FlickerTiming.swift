import Foundation

/// Target therapeutic flicker frequency from Aguilera et al. (2025) / Singer et al. (2018) vGENUS protocol.
public let kTargetFlickerHz: Double = 40.0

public enum DutyCyclePreference: String, CaseIterable, Identifiable, Codable {
    /// 2 frames ON, 1 frame OFF at 120 Hz (66.7% ON) — easier to read in Overlay mode.
    case bright67 = "bright67"
    /// 1 frame ON, 2 frames OFF at 120 Hz (33.3% ON) — stronger dark phase.
    case dark33 = "dark33"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .bright67: return "67% ON (2 on / 1 off)"
        case .dark33: return "33% ON (1 on / 2 off)"
        }
    }
}

public struct FlickerSchedule: Equatable {
    /// Whether this refresh rate is an exact integer multiple of 40 Hz (≥ 80 Hz).
    public let isExact40Hz: Bool
    /// Nominal display refresh rate in Hz.
    public let refreshRateHz: Int
    /// Frames per 40 Hz cycle when `isExact40Hz` is true (e.g., 2 at 80 Hz, 3 at 120 Hz, 6 at 240 Hz).
    public let framesPerCycle: Int
    /// Number of ON frames per cycle when `isExact40Hz` is true.
    public let onFramesPerCycle: Int
    /// Effective duty cycle in (0, 1).
    public let dutyCycle: Double

    public var offFramesPerCycle: Int {
        max(0, framesPerCycle - onFramesPerCycle)
    }

    public var dutyCyclePercent: Int {
        Int((dutyCycle * 100.0).rounded())
    }

    public var description: String {
        if isExact40Hz {
            return "Exact 40 Hz (\(onFramesPerCycle) on / \(offFramesPerCycle) off, \(dutyCyclePercent)% duty)"
        } else {
            return "Aliased at \(refreshRateHz) Hz (needs 80, 120, 160, or 240 Hz)"
        }
    }

    /// Compute the optimal VSync-locked schedule for a given display refresh rate.
    public static func compute(
        refreshRateHz: Int,
        dutyPreference: DutyCyclePreference
    ) -> FlickerSchedule {
        let rate = max(1, refreshRateHz)
        let target = Int(kTargetFlickerHz) // 40

        if rate >= target * 2 && rate % target == 0 {
            let framesPerCycle = rate / target
            let onFrames: Int
            if framesPerCycle % 2 == 0 {
                // Exact 50% duty cycle (e.g., 80 Hz, 160 Hz, 240 Hz)
                onFrames = framesPerCycle / 2
            } else {
                // Odd multiple (e.g., 120 Hz = 3 frames/cycle, 200 Hz = 5 frames/cycle)
                switch dutyPreference {
                case .bright67:
                    onFrames = (framesPerCycle + 1) / 2
                case .dark33:
                    onFrames = framesPerCycle / 2
                }
            }
            return FlickerSchedule(
                isExact40Hz: true,
                refreshRateHz: rate,
                framesPerCycle: framesPerCycle,
                onFramesPerCycle: onFrames,
                dutyCycle: Double(onFrames) / Double(framesPerCycle)
            )
        } else {
            return FlickerSchedule(
                isExact40Hz: false,
                refreshRateHz: rate,
                framesPerCycle: 0,
                onFramesPerCycle: 0,
                dutyCycle: 0.5
            )
        }
    }

    /// Determine whether the display should be in the ON (bright / un-dimmed) state for a given frame.
    /// - Parameters:
    ///   - frameIndex: Monotonic frame index (or phase-locked VSync index).
    ///   - targetTimestamp: DisplayLink target timestamp in seconds (used as fallback on non-exact refresh rates).
    public func isFrameOn(frameIndex: Int64, targetTimestamp: Double) -> Bool {
        if isExact40Hz && framesPerCycle > 0 {
            let mod = Int(((frameIndex % Int64(framesPerCycle)) + Int64(framesPerCycle)) % Int64(framesPerCycle))
            return mod < onFramesPerCycle
        } else {
            // Fallback for preview on unsupported refresh rates (will alias on 30/60 Hz)
            let period = 1.0 / kTargetFlickerHz
            let phase = targetTimestamp.truncatingRemainder(dividingBy: period)
            let normalized = phase < 0 ? phase + period : phase
            return normalized < (period * 0.5)
        }
    }
}

/// Convert a correlated color temperature in Kelvin (e.g. 4000–4500K as in Aguilera et al., 2025)
/// to linear-ish sRGB (r, g, b) components in [0, 1] using Tanner Helland's approximation.
public func kelvinToRGB(_ kelvin: Double) -> (r: Double, g: Double, b: Double) {
    let temp = min(max(kelvin, 1000.0), 40000.0) / 100.0

    let r: Double
    if temp <= 66.0 {
        r = 255.0
    } else {
        r = 329.698727446 * pow(temp - 60.0, -0.1332047592)
    }

    let g: Double
    if temp <= 66.0 {
        g = 99.4708025861 * log(temp) - 161.1195681661
    } else {
        g = 288.1221695283 * pow(temp - 60.0, -0.0755148492)
    }

    let b: Double
    if temp >= 66.0 {
        b = 255.0
    } else if temp <= 19.0 {
        b = 0.0
    } else {
        b = 138.5177312231 * log(temp - 10.0) - 305.0447927307
    }

    return (
        r: min(max(r, 0.0), 255.0) / 255.0,
        g: min(max(g, 0.0), 255.0) / 255.0,
        b: min(max(b, 0.0), 255.0) / 255.0
    )
}
