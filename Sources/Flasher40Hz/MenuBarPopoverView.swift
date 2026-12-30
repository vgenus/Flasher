import Flasher40HzCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var state: FlickerAppState
    let onToggle: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            heroCard

            if !state.safetyAcknowledged {
                safetyCard
            } else {
                visualCard
                audioCard
                sessionAndDisplaysCard
            }

            footerBar
        }
        .padding(12)
        .frame(width: 344)
        .animation(.snappy(duration: 0.2), value: state.isRunning)
        .animation(.snappy(duration: 0.2), value: state.mode)
        .animation(.snappy(duration: 0.2), value: state.audioEnabled)
        .animation(.snappy(duration: 0.2), value: state.safetyAcknowledged)
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                SquareWaveEmblem(isActive: state.isRunning)
                    .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Flasher 40 Hz")
                            .font(.system(size: 14, weight: .semibold))
                        statusPill
                    }
                    Text(heroSubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if state.isRunning, let remaining = state.remainingSeconds {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(formatDuration(remaining))
                            .font(.system(size: 15, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                        Text("remaining")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if state.safetyAcknowledged {
                Button(action: onToggle) {
                    HStack(spacing: 8) {
                        Image(systemName: state.isRunning ? "stop.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(state.isRunning ? "Stop Stimulation" : "Start 40 Hz Stimulation")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        HStack(spacing: 4) {
                            keyCap("`")
                            keyCap("⌘⌥F")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(primaryButtonFill)
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(!state.isRunning && !state.canStart)
                .opacity((!state.isRunning && !state.canStart) ? 0.45 : 1.0)
            }

            if let msg = state.lastStatusMessage {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11))
                    Text(msg)
                        .font(.system(size: 11))
                    Spacer()
                }
                .foregroundStyle(.orange)
            }
        }
        .padding(12)
        .background(cardBackground)
    }

    private var statusPill: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(state.isRunning ? Color.green : Color.secondary.opacity(0.45))
                .frame(width: 6, height: 6)
            Text(state.isRunning ? "LIVE" : "IDLE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(state.isRunning ? Color.green : Color.secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule().fill(state.isRunning ? Color.green.opacity(0.14) : Color.primary.opacity(0.06))
        )
    }

    private var heroSubtitle: String {
        if state.isRunning {
            if let first = state.targetDisplays.first, let t = state.telemetryByDisplay[first.id] {
                let audioTag = state.audioEnabled ? " + Audio" : ""
                return String(format: "%.2f Hz%@ • %.0f Hz VSync", t.effectiveFlickerHz, audioTag, t.measuredFPS)
            }
            return state.audioEnabled ? "Visual + Synchronized Audio Active" : "40 Hz Visual Stimulation Active"
        }
        return "vGENUS Visual & Auditory Entrainment"
    }

    private var primaryButtonFill: LinearGradient {
        if state.isRunning {
            return LinearGradient(
                colors: [Color(red: 0.90, green: 0.24, blue: 0.24), Color(red: 0.76, green: 0.16, blue: 0.18)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [Color.accentColor, Color.accentColor.opacity(0.84)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // MARK: - Safety Gate Card

    private var safetyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.orange)
                Text("Photosensitive Safety Notice")
                    .font(.system(size: 13, weight: .semibold))
            }

            Text("40 Hz flashing light can trigger seizures in people with photosensitive epilepsy and may cause eye strain or headaches. This is an experimental wellness tool, not an FDA-approved medical device.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Text("Instant stop anytime:")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                keyCap("`", dark: false)
                keyCap("⌘⌥F", dark: false)
                keyCap("⌘⌥Esc", dark: false)
            }

            Button {
                state.safetyAcknowledged = true
            } label: {
                Text("I Understand — Enable Controls")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.orange))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.75)
                )
        )
    }

    // MARK: - Visual Stimulation Card

    private var visualCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Visual Stimulation", systemImage: "sparkles")

            HStack(spacing: 8) {
                modeTile(
                    mode: .overlay,
                    icon: "macwindow.on.rectangle",
                    title: "Overlay",
                    caption: "Work while flickering"
                )
                modeTile(
                    mode: .fullScreenLight,
                    icon: "sun.max.fill",
                    title: "Therapy Lamp",
                    caption: "4000–4500K screen"
                )
            }

            if state.mode == .overlay {
                labeledSlider(
                    title: "Flicker Depth",
                    valueText: "\(Int((state.overlayOpacity * 100).rounded()))%",
                    value: $state.overlayOpacity,
                    range: 0.15...1.0,
                    step: 0.05
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Color Temperature")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(Int(state.colorTemperatureK.rounded()))K")
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .monospacedDigit()
                        }
                        ZStack(alignment: .leading) {
                            LinearGradient(
                                colors: [
                                    Color(red: 1.0, green: 0.68, blue: 0.36),
                                    Color(red: 1.0, green: 0.87, blue: 0.70),
                                    Color(red: 0.94, green: 0.96, blue: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(height: 4)
                            .clipShape(Capsule())
                            .opacity(0.65)

                            Slider(value: $state.colorTemperatureK, in: 2700...6500, step: 50)
                                .controlSize(.small)
                        }
                    }

                    labeledSlider(
                        title: "Brightness",
                        valueText: "\(Int((state.lightBrightness * 100).rounded()))%",
                        value: $state.lightBrightness,
                        range: 0.10...1.0,
                        step: 0.05
                    )
                }
            }

            if state.anyTargetNeedsOddDutyChoice {
                VStack(alignment: .leading, spacing: 5) {
                    Text("120 Hz Duty Cycle")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(DutyCyclePreference.allCases) { pref in
                            pillButton(
                                title: pref == .bright67 ? "67% ON (2/1)" : "33% ON (1/2)",
                                isSelected: state.dutyPreference == pref
                            ) {
                                state.dutyPreference = pref
                            }
                        }
                    }
                }
            }
        }
        .padding(11)
        .background(cardBackground)
    }

    private func modeTile(
        mode: FlickerMode,
        icon: String,
        title: String,
        caption: String
    ) -> some View {
        let selected = state.mode == mode
        return Button {
            state.mode = mode
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(caption)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.035))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                selected ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.07),
                                lineWidth: selected ? 1 : 0.5
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Audio Stimulation Card

    private var audioCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                sectionHeader(
                    "Synced Audio Pulses",
                    systemImage: state.audioEnabled ? "waveform.badge.mic" : "speaker.slash"
                )
                Spacer()
                Toggle("", isOn: $state.audioEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            if state.audioEnabled {
                HStack(spacing: 6) {
                    ForEach(AudioPulseStyle.allCases) { style in
                        pillButton(
                            title: style.label,
                            isSelected: state.audioStyle == style
                        ) {
                            state.audioStyle = style
                        }
                    }
                }

                labeledSlider(
                    title: "Volume",
                    valueText: "\(Int((state.audioVolume * 100).rounded()))%",
                    value: $state.audioVolume,
                    range: 0.05...1.0,
                    step: 0.05
                )

                Text("1 ms pulse every 25 ms (4% duty), onset-locked to visual VSync.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(11)
        .background(cardBackground)
    }

    // MARK: - Session & Displays Card

    private var sessionAndDisplaysCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Compact Session Timer Pill Row
            VStack(alignment: .leading, spacing: 5) {
                sectionHeader("Session Duration", systemImage: "timer")
                HStack(spacing: 5) {
                    ForEach(SessionDurationOption.allCases) { opt in
                        let shortLabel: String = {
                            switch opt {
                            case .fifteenMin: return "15m"
                            case .thirtyMin: return "30m"
                            case .sixtyMin: return "60m"
                            case .unlimited: return "∞"
                            }
                        }()
                        pillButton(
                            title: shortLabel,
                            isSelected: state.sessionDuration == opt
                        ) {
                            state.sessionDuration = opt
                        }
                    }
                }
            }

            Divider().opacity(0.5)

            // Displays
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    sectionHeader("Displays", systemImage: "display")
                    Spacer()
                    if state.displays.count > 1 {
                        Picker("", selection: displaySelectionBinding) {
                            Text("All (\(state.displays.count))").tag(UInt32(0))
                            ForEach(state.displays) { d in
                                Text(d.name).tag(d.id)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.mini)
                        .frame(maxWidth: 150)
                    }
                }

                ForEach(state.targetDisplays, id: \.id) { display in
                    displayRow(for: display)
                }

                if !state.allTargetsSupportExact40Hz {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            Text("True 40 Hz requires 80, 120, 160, or 240 Hz in System Settings → Displays.")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Toggle("Allow aliased preview (testing only)", isOn: $state.allowAliasedPreview)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 11))
                    }
                    .padding(7)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.orange.opacity(0.08))
                    )
                }
            }
        }
        .padding(11)
        .background(cardBackground)
    }

    private func displayRow(for display: DisplayDescriptor) -> some View {
        let schedule = display.schedule(dutyPreference: state.dutyPreference)
        let telemetry = state.telemetryByDisplay[display.id]

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(schedule.isExact40Hz ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text(display.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                Spacer()
                Text("\(display.refreshRateHz) Hz")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(
                            schedule.isExact40Hz
                                ? Color.green.opacity(0.14)
                                : Color.orange.opacity(0.16)
                        )
                    )
                    .foregroundStyle(schedule.isExact40Hz ? Color.green : Color.orange)
            }

            if state.isRunning, let t = telemetry {
                HStack(spacing: 8) {
                    Text(String(format: "VSync %.1f Hz", t.measuredFPS))
                    Text("•")
                    Text(String(format: "%.2f Hz", t.effectiveFlickerHz))
                    Text("•")
                    Text("\(t.droppedFrames) dropped")
                        .foregroundStyle(t.droppedFrames > 0 ? Color.orange : Color.secondary)
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
            } else {
                Text(schedule.description)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            HStack(spacing: 4) {
                Text("Emergency Stop")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                keyCap("⌘⌥Esc", dark: false)
            }
            Spacer()
            Button(action: onQuit) {
                Text("Quit")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Reusable Components

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
    }

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
        }
    }

    private func labeledSlider(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(valueText)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
                .controlSize(.small)
        }
    }

    private func pillButton(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.06),
                                    lineWidth: isSelected ? 1 : 0.5
                                )
                        )
                )
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func keyCap(_ text: String, dark: Bool = true) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(dark ? Color.white.opacity(0.20) : Color.primary.opacity(0.07))
            )
            .foregroundStyle(dark ? Color.white : Color.secondary)
    }

    private var displaySelectionBinding: Binding<UInt32> {
        Binding(
            get: {
                switch state.displaySelection {
                case .all: return 0
                case .single(let id): return id
                }
            },
            set: { newValue in
                if newValue == 0 {
                    state.displaySelection = .all
                } else {
                    state.displaySelection = .single(newValue)
                }
            }
        )
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}

/// Crisp vector square-wave emblem matching the app & menu bar icon.
private struct SquareWaveEmblem: View {
    let isActive: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: isActive
                            ? [Color(red: 0.14, green: 0.18, blue: 0.34), Color(red: 0.06, green: 0.08, blue: 0.16)]
                            : [Color(red: 0.12, green: 0.13, blue: 0.19), Color(red: 0.06, green: 0.07, blue: 0.11)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isActive ? Color(red: 0.98, green: 0.85, blue: 0.55).opacity(0.6) : Color.white.opacity(0.12),
                            lineWidth: 0.75
                        )
                )

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let lowY = h * 0.66
                let highY = h * 0.34
                let x0 = w * 0.18
                let step = (w * 0.64) / 4.0

                Path { p in
                    p.move(to: CGPoint(x: x0, y: lowY))
                    p.addLine(to: CGPoint(x: x0, y: highY))
                    p.addLine(to: CGPoint(x: x0 + step, y: highY))
                    p.addLine(to: CGPoint(x: x0 + step, y: lowY))
                    p.addLine(to: CGPoint(x: x0 + step * 2, y: lowY))
                    p.addLine(to: CGPoint(x: x0 + step * 2, y: highY))
                    p.addLine(to: CGPoint(x: x0 + step * 3, y: highY))
                    p.addLine(to: CGPoint(x: x0 + step * 3, y: lowY))
                    p.addLine(to: CGPoint(x: x0 + step * 4, y: lowY))
                }
                .stroke(
                    isActive ? Color(red: 0.98, green: 0.88, blue: 0.62) : Color.white.opacity(0.85),
                    style: StrokeStyle(lineWidth: 2.0, lineCap: .square, lineJoin: .miter)
                )
            }
        }
        .shadow(color: isActive ? Color(red: 0.98, green: 0.85, blue: 0.55).opacity(0.25) : .clear, radius: 5)
    }
}
