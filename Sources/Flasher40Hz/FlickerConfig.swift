import Combine
import CoreGraphics
import Flasher40HzCore
import Foundation

enum FlickerMode: String, CaseIterable, Identifiable, Codable {
    /// Click-through black flicker over the desktop so you can keep using your Mac.
    case overlay = "overlay"
    /// Dedicated full-screen 4000–4500K light lamp matching Aguilera et al. (2025).
    case fullScreenLight = "fullScreenLight"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .overlay: return "Overlay"
        case .fullScreenLight: return "Full-Screen Light"
        }
    }

    var subtitle: String {
        switch self {
        case .overlay: return "Click-through flicker over your desktop"
        case .fullScreenLight: return "4000–4500K therapy lamp (study protocol)"
        }
    }
}

enum SessionDurationOption: Int, CaseIterable, Identifiable {
    case fifteenMin = 15
    case thirtyMin = 30
    case sixtyMin = 60
    case unlimited = 0

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .fifteenMin: return "15 min"
        case .thirtyMin: return "30 min"
        case .sixtyMin: return "60 min (Study)"
        case .unlimited: return "Unlimited"
        }
    }

    var seconds: TimeInterval? {
        rawValue == 0 ? nil : TimeInterval(rawValue * 60)
    }
}

enum DisplaySelection: Equatable {
    case all
    case single(CGDirectDisplayID)
}

struct LiveTelemetry: Equatable {
    var measuredFPS: Double = 0
    var effectiveFlickerHz: Double = 0
    var droppedFrames: Int = 0
    var isExact40Hz: Bool = false
    var dutyCyclePercent: Int = 50
}

/// Snapshot passed to the Metal renderer on each config change (lock-free / main-thread updated).
struct RenderParameters: Equatable {
    var mode: FlickerMode
    var dutyPreference: DutyCyclePreference
    var overlayOpacity: Double
    var colorTemperatureK: Double
    var lightBrightness: Double
}

@MainActor
final class FlickerAppState: ObservableObject {
    private enum Keys {
        static let mode = "flasher.mode"
        static let duty = "flasher.duty"
        static let overlayOpacity = "flasher.overlayOpacity"
        static let colorTempK = "flasher.colorTempK"
        static let lightBrightness = "flasher.lightBrightness"
        static let sessionMinutes = "flasher.sessionMinutes"
        static let safetyAcknowledged = "flasher.safetyAcknowledged"
        static let allowAliasedPreview = "flasher.allowAliasedPreview"
        static let audioEnabled = "flasher.audioEnabled"
        static let audioStyle = "flasher.audioStyle"
        static let audioVolume = "flasher.audioVolume"
    }

    @Published var isRunning: Bool = false
    @Published var mode: FlickerMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Keys.mode) }
    }
    @Published var dutyPreference: DutyCyclePreference {
        didSet { UserDefaults.standard.set(dutyPreference.rawValue, forKey: Keys.duty) }
    }
    /// Opacity of the black OFF frame in Overlay mode (0.1 ... 1.0). Default 1.0 = full on/off.
    @Published var overlayOpacity: Double {
        didSet { UserDefaults.standard.set(overlayOpacity, forKey: Keys.overlayOpacity) }
    }
    /// Color temperature in Kelvin for Full-Screen Light mode. Study uses 4000–4500K.
    @Published var colorTemperatureK: Double {
        didSet { UserDefaults.standard.set(colorTemperatureK, forKey: Keys.colorTempK) }
    }
    /// Brightness multiplier for Full-Screen Light mode (0.1 ... 1.0).
    @Published var lightBrightness: Double {
        didSet { UserDefaults.standard.set(lightBrightness, forKey: Keys.lightBrightness) }
    }
    @Published var sessionDuration: SessionDurationOption {
        didSet { UserDefaults.standard.set(sessionDuration.rawValue, forKey: Keys.sessionMinutes) }
    }
    @Published var safetyAcknowledged: Bool {
        didSet { UserDefaults.standard.set(safetyAcknowledged, forKey: Keys.safetyAcknowledged) }
    }
    @Published var allowAliasedPreview: Bool {
        didSet { UserDefaults.standard.set(allowAliasedPreview, forKey: Keys.allowAliasedPreview) }
    }
    /// Synchronized 40 Hz auditory pulses (Chan et al., 2022: 1 ms pulse every 25 ms, onset-aligned with visual ON).
    @Published var audioEnabled: Bool {
        didSet { UserDefaults.standard.set(audioEnabled, forKey: Keys.audioEnabled) }
    }
    @Published var audioStyle: AudioPulseStyle {
        didSet { UserDefaults.standard.set(audioStyle.rawValue, forKey: Keys.audioStyle) }
    }
    @Published var audioVolume: Double {
        didSet { UserDefaults.standard.set(audioVolume, forKey: Keys.audioVolume) }
    }

    @Published var displays: [DisplayDescriptor] = []
    @Published var displaySelection: DisplaySelection = .all
    @Published var remainingSeconds: TimeInterval? = nil
    @Published var telemetryByDisplay: [CGDirectDisplayID: LiveTelemetry] = [:]
    @Published var lastStatusMessage: String? = nil

    init() {
        let d = UserDefaults.standard
        self.mode = FlickerMode(rawValue: d.string(forKey: Keys.mode) ?? "") ?? .overlay
        self.dutyPreference = DutyCyclePreference(rawValue: d.string(forKey: Keys.duty) ?? "") ?? .bright67
        self.overlayOpacity = d.object(forKey: Keys.overlayOpacity) != nil ? d.double(forKey: Keys.overlayOpacity) : 1.0
        self.colorTemperatureK = d.object(forKey: Keys.colorTempK) != nil ? d.double(forKey: Keys.colorTempK) : 4250.0
        self.lightBrightness = d.object(forKey: Keys.lightBrightness) != nil ? d.double(forKey: Keys.lightBrightness) : 0.85
        let mins = d.object(forKey: Keys.sessionMinutes) != nil ? d.integer(forKey: Keys.sessionMinutes) : 60
        self.sessionDuration = SessionDurationOption(rawValue: mins) ?? .sixtyMin
        self.safetyAcknowledged = d.bool(forKey: Keys.safetyAcknowledged)
        self.allowAliasedPreview = d.bool(forKey: Keys.allowAliasedPreview)
        self.audioEnabled = d.bool(forKey: Keys.audioEnabled)
        self.audioStyle = AudioPulseStyle(rawValue: d.string(forKey: Keys.audioStyle) ?? "") ?? .studyClick
        self.audioVolume = d.object(forKey: Keys.audioVolume) != nil ? d.double(forKey: Keys.audioVolume) : 0.35
        refreshDisplays()
    }

    var renderParameters: RenderParameters {
        RenderParameters(
            mode: mode,
            dutyPreference: dutyPreference,
            overlayOpacity: overlayOpacity,
            colorTemperatureK: colorTemperatureK,
            lightBrightness: lightBrightness
        )
    }

    func refreshDisplays() {
        let current = DisplayDescriptor.allConnected()
        displays = current
        if case .single(let id) = displaySelection, !current.contains(where: { $0.id == id }) {
            displaySelection = .all
        }
    }

    var targetDisplays: [DisplayDescriptor] {
        switch displaySelection {
        case .all:
            return displays
        case .single(let id):
            return displays.filter { $0.id == id }
        }
    }

    var allTargetsSupportExact40Hz: Bool {
        let targets = targetDisplays
        return !targets.isEmpty && targets.allSatisfy {
            $0.schedule(dutyPreference: dutyPreference).isExact40Hz
        }
    }

    var anyTargetNeedsOddDutyChoice: Bool {
        targetDisplays.contains { d in
            let s = d.schedule(dutyPreference: dutyPreference)
            return s.isExact40Hz && s.framesPerCycle % 2 == 1
        }
    }

    var canStart: Bool {
        guard safetyAcknowledged, !targetDisplays.isEmpty else { return false }
        return allTargetsSupportExact40Hz || allowAliasedPreview
    }
}
