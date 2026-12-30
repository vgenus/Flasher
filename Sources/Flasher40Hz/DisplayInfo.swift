import AppKit
import CoreGraphics
import Flasher40HzCore

struct DisplayDescriptor: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let name: String
    let width: Int
    let height: Int
    let refreshRateHz: Int
    let isMain: Bool

    func schedule(dutyPreference: DutyCyclePreference) -> FlickerSchedule {
        FlickerSchedule.compute(refreshRateHz: refreshRateHz, dutyPreference: dutyPreference)
    }

    var resolutionLabel: String {
        "\(width)×\(height)"
    }

    static func allConnected() -> [DisplayDescriptor] {
        NSScreen.screens.compactMap { screen in
            guard let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let displayID = CGDirectDisplayID(screenNumber.uint32Value)
            let maxFPS = screen.maximumFramesPerSecond
            let cgRefresh: Int = {
                if let mode = CGDisplayCopyDisplayMode(displayID), mode.refreshRate > 0 {
                    return Int(mode.refreshRate.rounded())
                }
                return maxFPS
            }()
            // Prefer the higher of maximumFramesPerSecond (ProMotion 120 Hz) and CGDisplayMode refresh rate
            let effectiveHz = max(maxFPS, cgRefresh)
            let pixelW = Int(screen.frame.width * screen.backingScaleFactor)
            let pixelH = Int(screen.frame.height * screen.backingScaleFactor)
            return DisplayDescriptor(
                id: displayID,
                name: screen.localizedName,
                width: pixelW,
                height: pixelH,
                refreshRateHz: effectiveHz,
                isMain: CGDisplayIsMain(displayID) != 0
            )
        }
    }

    static func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDirectDisplayID(num.uint32Value) == displayID
        }
    }
}
