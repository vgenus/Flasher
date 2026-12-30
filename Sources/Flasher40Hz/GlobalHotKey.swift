import Carbon
import Foundation

/// Registers system-wide hotkeys via Carbon without requiring Accessibility permissions.
/// - ` (Grave/Backtick) or ⌘⌥F: Toggle 40 Hz flicker on/off
/// - ⌘⌥Esc: Instant emergency stop
final class GlobalHotKeyManager {
    private var eventHandlerRef: EventHandlerRef?
    private var toggleHotKeyRef: EventHotKeyRef?
    private var graveToggleHotKeyRef: EventHotKeyRef?
    private var emergencyStopHotKeyRef: EventHotKeyRef?

    var onToggle: (() -> Void)?
    var onEmergencyStop: (() -> Void)?

    private static let signature: OSType = 0x464C3430 // 'FL40'
    private static let toggleID: UInt32 = 1
    private static let stopID: UInt32 = 2
    private static let graveToggleID: UInt32 = 3

    init() {
        installHandler()
        registerHotKeys()
    }

    deinit {
        if let ref = toggleHotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let ref = graveToggleHotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let ref = emergencyStopHotKeyRef {
            UnregisterEventHotKey(ref)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, event, userData in
            guard let event = event, let userData = userData else {
                return OSStatus(eventNotHandledErr)
            }
            let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == GlobalHotKeyManager.signature else {
                return OSStatus(eventNotHandledErr)
            }

            DispatchQueue.main.async {
                switch hotKeyID.id {
                case GlobalHotKeyManager.toggleID, GlobalHotKeyManager.graveToggleID:
                    manager.onToggle?()
                case GlobalHotKeyManager.stopID:
                    manager.onEmergencyStop?()
                default:
                    break
                }
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )
    }

    private func registerHotKeys() {
        let modifiers = UInt32(cmdKey | optionKey)

        // ⌘⌥F (Toggle)
        let toggleHotKeyID = EventHotKeyID(signature: Self.signature, id: Self.toggleID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_F),
            modifiers,
            toggleHotKeyID,
            GetApplicationEventTarget(),
            0,
            &toggleHotKeyRef
        )

        // ` (Grave/Backtick — single-key toggle)
        let graveHotKeyID = EventHotKeyID(signature: Self.signature, id: Self.graveToggleID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_Grave),
            0,
            graveHotKeyID,
            GetApplicationEventTarget(),
            0,
            &graveToggleHotKeyRef
        )

        // ⌘⌥Esc (Emergency Stop)
        let stopHotKeyID = EventHotKeyID(signature: Self.signature, id: Self.stopID)
        RegisterEventHotKey(
            UInt32(kVK_Escape),
            modifiers,
            stopHotKeyID,
            GetApplicationEventTarget(),
            0,
            &emergencyStopHotKeyRef
        )
    }
}
