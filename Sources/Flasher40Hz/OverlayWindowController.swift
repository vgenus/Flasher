import AppKit
import CoreGraphics

/// Borderless overlay window that covers a single display (including menu bar and Dock)
/// while remaining below system popovers/menus so the menu bar control panel stays accessible.
final class FlickerOverlayWindow: NSWindow {
    var onEscapePressed: (() -> Void)?

    override var canBecomeKey: Bool {
        // Only accept key events when mouse events are NOT ignored (i.e. Full-Screen Light mode),
        // so Escape can immediately stop a dedicated light session.
        !ignoresMouseEvents
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onEscapePressed?()
        } else {
            super.keyDown(with: event)
        }
    }
}

/// Manages one Metal-backed overlay window per selected display.
@MainActor
final class OverlayWindowController {
    private struct ActiveDisplayWindow {
        let displayID: CGDirectDisplayID
        let window: FlickerOverlayWindow
        let view: MetalFlickerView
    }

    private var activeWindows: [ActiveDisplayWindow] = []
    var onTelemetry: ((CGDirectDisplayID, LiveTelemetry) -> Void)?
    var onEmergencyStop: (() -> Void)?

    func start(displays: [DisplayDescriptor], parameters: RenderParameters) {
        stop()

        // Level just above the status bar (25), but below pop-up menus / status item popovers (101)
        // so the menu bar popover stays visible and clickable even in Full-Screen Light mode.
        let overlayLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)

        for descriptor in displays {
            guard let screen = DisplayDescriptor.screen(for: descriptor.id) else { continue }

            let window = FlickerOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.setFrame(screen.frame, display: true)
            window.level = overlayLevel
            window.backgroundColor = .clear
            window.isOpaque = (parameters.mode == .fullScreenLight)
            window.hasShadow = false
            window.ignoresMouseEvents = (parameters.mode == .overlay)
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .stationary,
                .ignoresCycle
            ]
            window.onEscapePressed = { [weak self] in
                self?.onEmergencyStop?()
            }

            let contentRect = NSRect(origin: .zero, size: screen.frame.size)
            guard let flickerView = MetalFlickerView(
                frame: contentRect,
                displayID: descriptor.id,
                nominalRefreshRateHz: descriptor.refreshRateHz,
                parameters: parameters
            ) else {
                continue
            }

            flickerView.onTelemetry = { [weak self] displayID, telemetry in
                Task { @MainActor in
                    self?.onTelemetry?(displayID, telemetry)
                }
            }

            window.contentView = flickerView
            if parameters.mode == .fullScreenLight {
                window.makeKeyAndOrderFront(nil)
            } else {
                window.orderFrontRegardless()
            }
            flickerView.start()

            activeWindows.append(ActiveDisplayWindow(
                displayID: descriptor.id,
                window: window,
                view: flickerView
            ))
        }
    }

    func updateParameters(_ parameters: RenderParameters) {
        for item in activeWindows {
            item.window.ignoresMouseEvents = (parameters.mode == .overlay)
            item.window.isOpaque = (parameters.mode == .fullScreenLight)
            item.view.updateParameters(parameters)
        }
    }

    func stop() {
        for item in activeWindows {
            item.view.stop()
            item.window.orderOut(nil)
        }
        activeWindows.removeAll()
    }
}
