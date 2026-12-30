import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let state = FlickerAppState()
    private let overlayController = OverlayWindowController()
    private let audioEngine = AudioPulseEngine()
    private var hotKeyManager: GlobalHotKeyManager?
    private var cancellables: Set<AnyCancellable> = []
    private var sessionTimer: Timer?
    private var sleepAssertionToken: NSObjectProtocol?
    private var outsideClickMonitor: Any?
    private lazy var squareWaveIcon: NSImage = Self.makeSquareWaveStatusIcon(lineWidth: 1.5)
    private lazy var squareWaveActiveIcon: NSImage = Self.makeSquareWaveStatusIcon(lineWidth: 2.0)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        setupBindings()
        setupHotKeys()
        setupSystemNotifications()

        // Open the popover on first launch so the user immediately sees the menu bar controls
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.showPopover()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeOutsideClickMonitor()
        stopFlicker()
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusItemAppearance()

        if let button = statusItem.button {
            button.action = #selector(handleStatusItemClick(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self

        let rootView = MenuBarPopoverView(
            state: state,
            onToggle: { [weak self] in self?.toggleFlicker() },
            onQuit: { NSApp.terminate(nil) }
        )
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController
    }

    private func setupBindings() {
        overlayController.onTelemetry = { [weak self] displayID, telemetry in
            self?.state.telemetryByDisplay[displayID] = telemetry
        }

        overlayController.onEmergencyStop = { [weak self] in
            self?.stopFlicker()
        }

        // Live-update active Metal renderer when parameters change while running
        Publishers.CombineLatest4(
            state.$mode,
            state.$dutyPreference,
            state.$overlayOpacity,
            Publishers.CombineLatest(state.$colorTemperatureK, state.$lightBrightness)
        )
        .dropFirst()
        .sink { [weak self] _, _, _, _ in
            guard let self = self, self.state.isRunning else { return }
            self.overlayController.updateParameters(self.state.renderParameters)
        }
        .store(in: &cancellables)

        // Rebuild windows if the user changes selected displays while running
        state.$displaySelection
            .dropFirst()
            .sink { [weak self] _ in
                guard let self = self, self.state.isRunning else { return }
                self.startFlicker()
            }
            .store(in: &cancellables)

        // Live-update or toggle synchronized 40 Hz audio while running
        Publishers.CombineLatest3(
            state.$audioEnabled,
            state.$audioStyle,
            state.$audioVolume
        )
        .dropFirst()
        .sink { [weak self] enabled, style, volume in
            guard let self = self, self.state.isRunning else { return }
            if enabled {
                self.audioEngine.start(style: style, volume: volume)
            } else {
                self.audioEngine.stop()
            }
        }
        .store(in: &cancellables)
    }

    private func setupHotKeys() {
        let manager = GlobalHotKeyManager()
        manager.onToggle = { [weak self] in
            self?.toggleFlicker()
        }
        manager.onEmergencyStop = { [weak self] in
            self?.stopFlicker()
        }
        self.hotKeyManager = manager
    }

    private func setupSystemNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleApplicationDidResignActive),
            name: NSApplication.didResignActiveNotification,
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleScreensDidSleep),
            name: NSWorkspace.screensDidSleepNotification,
            object: nil
        )
    }

    // MARK: - Actions

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        let isRightClick = NSApp.currentEvent?.type == .rightMouseUp
            || (NSApp.currentEvent?.modifierFlags.contains(.control) == true)

        if isRightClick {
            if popover.isShown {
                closePopover(sender)
            }
            showContextMenu()
        } else {
            togglePopover(sender)
        }
    }

    private func showContextMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        let quitItem = NSMenuItem(title: "Quit Flasher 40 Hz", action: #selector(handleMenuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func handleMenuQuit() {
        NSApp.terminate(nil)
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        if popover.isShown {
            closePopover(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        state.refreshDisplays()
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        installOutsideClickMonitor()
    }

    private func closePopover(_ sender: Any? = nil) {
        popover.performClose(sender)
        removeOutsideClickMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        removeOutsideClickMonitor()
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.popover.isShown else { return }
                self.closePopover()
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    @objc private func handleApplicationDidResignActive() {
        if popover.isShown {
            closePopover()
        }
    }

    private func toggleFlicker() {
        if state.isRunning {
            stopFlicker()
        } else {
            startFlicker()
        }
    }

    private func startFlicker() {
        state.refreshDisplays()
        state.lastStatusMessage = nil

        guard state.safetyAcknowledged else {
            state.lastStatusMessage = "Please acknowledge the photosensitive safety warning first."
            showPopover()
            return
        }

        let targets = state.targetDisplays
        guard !targets.isEmpty else {
            state.lastStatusMessage = "No displays available."
            return
        }

        guard state.allTargetsSupportExact40Hz || state.allowAliasedPreview else {
            state.lastStatusMessage = "Display refresh rate is not a multiple of 40 Hz (needs 80/120/160/240 Hz)."
            showPopover()
            return
        }

        state.telemetryByDisplay.removeAll()
        overlayController.start(displays: targets, parameters: state.renderParameters)
        if state.audioEnabled {
            audioEngine.start(style: state.audioStyle, volume: state.audioVolume)
        } else {
            audioEngine.stop()
        }
        state.isRunning = true

        // Prevent display sleep during active therapy session
        if sleepAssertionToken == nil {
            sleepAssertionToken = ProcessInfo.processInfo.beginActivity(
                options: [.idleDisplaySleepDisabled, .userInitiated],
                reason: "40 Hz vGENUS visual stimulation session"
            )
        }

        startSessionTimer()
        updateStatusItemAppearance()
    }

    private func stopFlicker() {
        overlayController.stop()
        audioEngine.stop()
        sessionTimer?.invalidate()
        sessionTimer = nil
        state.remainingSeconds = nil
        state.isRunning = false

        if let token = sleepAssertionToken {
            ProcessInfo.processInfo.endActivity(token)
            sleepAssertionToken = nil
        }

        updateStatusItemAppearance()
    }

    private func startSessionTimer() {
        sessionTimer?.invalidate()
        sessionTimer = nil

        guard let duration = state.sessionDuration.seconds else {
            state.remainingSeconds = nil
            return
        }

        state.remainingSeconds = duration
        let endDate = Date().addingTimeInterval(duration)

        sessionTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.state.isRunning else { return }
                let remaining = endDate.timeIntervalSinceNow
                if remaining <= 0 {
                    self.stopFlicker()
                    self.state.lastStatusMessage = "Session complete (\(self.state.sessionDuration.label))."
                    NSSound.beep()
                } else {
                    self.state.remainingSeconds = remaining
                    self.updateStatusItemAppearance()
                }
            }
        }
    }

    private func updateStatusItemAppearance() {
        guard let button = statusItem.button else { return }
        button.image = state.isRunning ? squareWaveActiveIcon : squareWaveIcon
        button.imagePosition = .imageLeading

        if state.isRunning {
            if let remaining = state.remainingSeconds {
                let total = max(0, Int(remaining.rounded(.down)))
                button.title = String(format: " 40Hz %02d:%02d", total / 60, total % 60)
            } else {
                button.title = " 40Hz"
            }
        } else {
            button.title = ""
        }
    }

    /// Draws a crisp 18×18 template square-wave icon for the macOS menu bar.
    private static func makeSquareWaveStatusIcon(lineWidth: CGFloat) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            let path = NSBezierPath()
            path.lineWidth = lineWidth
            path.lineCapStyle = .square
            path.lineJoinStyle = .miter

            let lowY: CGFloat = 4.5
            let highY: CGFloat = 13.5

            // Two crisp square-wave cycles spanning x = 1.5 ... 16.5
            path.move(to: NSPoint(x: 1.5, y: lowY))
            path.line(to: NSPoint(x: 1.5, y: highY))
            path.line(to: NSPoint(x: 5.5, y: highY))
            path.line(to: NSPoint(x: 5.5, y: lowY))
            path.line(to: NSPoint(x: 9.5, y: lowY))
            path.line(to: NSPoint(x: 9.5, y: highY))
            path.line(to: NSPoint(x: 13.5, y: highY))
            path.line(to: NSPoint(x: 13.5, y: lowY))
            path.line(to: NSPoint(x: 16.5, y: lowY))

            NSColor.labelColor.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - System Notifications

    @objc private func handleScreenParametersChanged() {
        let wasRunning = state.isRunning
        state.refreshDisplays()
        if wasRunning {
            if state.canStart {
                startFlicker()
            } else {
                stopFlicker()
                state.lastStatusMessage = "Stopped: display configuration changed."
            }
        }
    }

    @objc private func handleScreensDidSleep() {
        if state.isRunning {
            stopFlicker()
            state.lastStatusMessage = "Stopped: display went to sleep."
        }
    }
}
