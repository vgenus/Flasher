import AppKit
import Flasher40HzCore
import Metal
import QuartzCore

/// High-precision, VSync-locked Metal view that renders a 40 Hz flicker at the display's native refresh rate.
/// Uses a tiny 16×16 Metal drawable scaled to fill the screen so GPU clear + compositing cost is near zero.
final class MetalFlickerView: NSView {
    private let displayID: CGDirectDisplayID
    private let nominalRefreshRateHz: Int
    private let metalDevice: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let metalLayer: CAMetalLayer

    private var displayLink: CADisplayLink?
    private var params: RenderParameters
    private var schedule: FlickerSchedule

    // Telemetry state
    private var lastTargetTimestamp: CFTimeInterval = 0
    private var smoothedFrameInterval: Double = 0
    private var droppedFrameCount: Int = 0
    private var frameCounter: Int64 = 0
    private var lastTelemetryReportTime: CFTimeInterval = 0
    var onTelemetry: ((CGDirectDisplayID, LiveTelemetry) -> Void)?

    init?(
        frame: NSRect,
        displayID: CGDirectDisplayID,
        nominalRefreshRateHz: Int,
        parameters: RenderParameters
    ) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            return nil
        }
        self.displayID = displayID
        self.nominalRefreshRateHz = max(1, nominalRefreshRateHz)
        self.metalDevice = device
        self.commandQueue = queue
        self.params = parameters
        self.schedule = FlickerSchedule.compute(
            refreshRateHz: self.nominalRefreshRateHz,
            dutyPreference: parameters.dutyPreference
        )
        self.metalLayer = CAMetalLayer()

        super.init(frame: frame)

        wantsLayer = true
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.presentsWithTransaction = false
        metalLayer.displaySyncEnabled = true
        metalLayer.magnificationFilter = .nearest
        metalLayer.minificationFilter = .nearest
        // 16x16 solid color texture is hardware-scaled across the entire screen with negligible GPU/VRAM cost.
        metalLayer.drawableSize = CGSize(width: 16, height: 16)
        metalLayer.isOpaque = (parameters.mode == .fullScreenLight)
        self.layer = metalLayer
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        metalLayer
    }

    func updateParameters(_ newParams: RenderParameters) {
        self.params = newParams
        self.schedule = FlickerSchedule.compute(
            refreshRateHz: nominalRefreshRateHz,
            dutyPreference: newParams.dutyPreference
        )
        metalLayer.isOpaque = (newParams.mode == .fullScreenLight)
    }

    func start() {
        stop()
        lastTargetTimestamp = 0
        smoothedFrameInterval = 1.0 / Double(nominalRefreshRateHz)
        droppedFrameCount = 0
        frameCounter = 0
        lastTelemetryReportTime = CACurrentMediaTime()

        let link = self.displayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        // Request the display's full refresh rate so ProMotion locks to 120 Hz instead of stepping down.
        let targetFPS = Float(max(60, nominalRefreshRateHz))
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: targetFPS,
            maximum: targetFPS,
            preferred: targetFPS
        )
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        let targetTS = link.targetTimestamp
        if lastTargetTimestamp > 0 {
            let dt = targetTS - lastTargetTimestamp
            if dt > 0 && dt < 1.0 {
                let expectedDt = 1.0 / Double(nominalRefreshRateHz)
                if dt > expectedDt * 1.5 {
                    let missed = max(1, Int((dt / expectedDt).rounded()) - 1)
                    droppedFrameCount += missed
                }
                smoothedFrameInterval = smoothedFrameInterval * 0.9 + dt * 0.1
            }
        }
        lastTargetTimestamp = targetTS

        // Phase-lock multi-monitor displays that share a refresh rate using the VSync timestamp,
        // while staying immune to floating-point jitter via rounded integer frame index.
        let phaseIndex: Int64
        if schedule.isExact40Hz {
            phaseIndex = Int64((targetTS * Double(nominalRefreshRateHz)).rounded())
        } else {
            phaseIndex = frameCounter
        }
        frameCounter += 1

        let isOn = schedule.isFrameOn(frameIndex: phaseIndex, targetTimestamp: targetTS)
        renderSolidFrame(isOn: isOn)

        // Throttle telemetry updates to ~2 Hz
        let now = CACurrentMediaTime()
        if now - lastTelemetryReportTime >= 0.5 {
            lastTelemetryReportTime = now
            let fps = smoothedFrameInterval > 0 ? (1.0 / smoothedFrameInterval) : 0
            let effectiveHz: Double
            if schedule.isExact40Hz && schedule.framesPerCycle > 0 {
                effectiveHz = fps / Double(schedule.framesPerCycle)
            } else {
                effectiveHz = min(fps / 2.0, kTargetFlickerHz)
            }
            let telemetry = LiveTelemetry(
                measuredFPS: fps,
                effectiveFlickerHz: effectiveHz,
                droppedFrames: droppedFrameCount,
                isExact40Hz: schedule.isExact40Hz,
                dutyCyclePercent: schedule.dutyCyclePercent
            )
            onTelemetry?(displayID, telemetry)
        }
    }

    private func renderSolidFrame(isOn: Bool) {
        guard let drawable = metalLayer.nextDrawable(),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let clearColor: MTLClearColor
        switch params.mode {
        case .overlay:
            if isOn {
                // Fully transparent — desktop shines through completely
                clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            } else {
                // Black dimming frame (premultiplied alpha: RGB=0, A=opacity)
                let alpha = min(max(params.overlayOpacity, 0.05), 1.0)
                clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: alpha)
            }
        case .fullScreenLight:
            if isOn {
                let rgb = kelvinToRGB(params.colorTemperatureK)
                let b = min(max(params.lightBrightness, 0.05), 1.0)
                clearColor = MTLClearColor(
                    red: rgb.r * b,
                    green: rgb.g * b,
                    blue: rgb.b * b,
                    alpha: 1.0
                )
            } else {
                clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1.0)
            }
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = clearColor

        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) {
            encoder.endEncoding()
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
