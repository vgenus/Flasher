# Flasher 40 Hz

A native macOS menu bar app for VSync-locked **40 Hz visual and auditory gamma entrainment (GENUS)**, built in Swift, Metal, and CoreAudio.

Inspired by preclinical and clinical 40 Hz sensory stimulation research:
- **Visual GENUS (vGENUS):** Aguilera et al. (2025), *"40 Hz light stimulation restores early brain dynamics alterations and associative memory in Alzheimer's disease model mice"*, *Imaging Neuroscience*, 3 (`doi:10.1162/IMAG.a.70`).
- **Combined Visual + Auditory GENUS:** Chan et al. (2022), *"Gamma frequency sensory stimulation in mild probable Alzheimer's dementia patients: Results of feasibility and pilot studies"*, *PLOS ONE*, 17(12): e0278412 (`doi:10.1371/journal.pone.0278412`).

> **Safety Warning:** 40 Hz flashing light can trigger seizures in people with photosensitive epilepsy and may cause eye strain, headaches, or discomfort. This software is an experimental wellness tool and is **not** an FDA-approved medical device. Press **`` ` ``**, **`⌘⌥F`**, or **`⌘⌥Esc`** at any time to stop immediately.

---

## Features

- **Two Visual Modes:**
  - **Overlay:** Click-through full-screen black flicker over your desktop so you can keep working normally, with configurable flicker depth (15%–100%).
  - **Therapy Lamp:** Dedicated full-screen 4000–4500K neutral-warm white light flickering at 40 Hz (matching the LED panels in both studies), with adjustable color temperature (2700K–6500K) and brightness. Press `Esc` to exit immediately.
- **Synchronized 40 Hz Audio Pulses:**
  - **1 ms Click (Study):** Exact 1 ms rectangular pulse every 25 ms (4% duty cycle, 24 ms inter-stimulus interval, AC-coupled zero DC mean), matching Chan et al. (2022).
  - **1 ms Soft Tone:** Optional gentler 1 ms Hann-windowed 1 kHz tone burst every 25 ms.
  - **Hardware Clock Alignment:** `AVAudioEngine` + `AVAudioSourceNode` uses CoreAudio's `mHostTime` (`mach_absolute_time`) plus `outputNode.presentationLatency` compensation so every audio pulse onset lands on the exact same `t = k × 0.025 s` timeline as the Metal VSync visual ON transition.
- **VSync-Locked Metal Renderer:**
  - Uses `CAMetalLayer` + `CADisplayLink` with `preferredFrameRateRange` to pin ProMotion displays at 120 Hz.
  - Renders a hardware-scaled 16×16 clear-pass texture for near-zero GPU/CPU and battery overhead.
- **Multi-Monitor & Live Telemetry:**
  - Flicker all connected displays (phase-locked) or choose an individual display.
  - Real-time VSync FPS, effective flicker frequency, and dropped-frame readout.
- **Session Timer & Sleep Management:**
  - 60-minute default (matching the 1-hour daily study protocol), plus 15m, 30m, and Unlimited (`∞`).
  - Prevents display sleep while a session is active and stops automatically if the display sleeps or disconnects.
- **Global Hotkeys (no Accessibility permission required):**
  - `` ` `` or `⌘⌥F` — Toggle 40 Hz stimulation on/off
  - `⌘⌥Esc` — Instant emergency stop
  - Right-click the square-wave menu bar icon → **Quit Flasher 40 Hz**

---

## Display Refresh Rate Requirements

| Refresh Rate | 40 Hz Accuracy | Frames / Cycle | Duty Cycle |
|---|---|---|---|
| **80 / 160 / 240 Hz** | Exact 40.0 Hz | 2 / 4 / 6 | **50% ON** (exact) |
| **120 Hz** (e.g., MacBook Pro ProMotion) | Exact 40.0 Hz | 3 | **67% ON** (2 on / 1 off) or **33% ON** (1 on / 2 off) |
| **30 / 60 / 75 / 144 Hz** | Aliased (not exact) | — | Blocked by default (optional preview toggle for testing) |

---

## Requirements

- macOS 14.0 (Sonoma) or later
- Swift 5.10+ / Xcode Command Line Tools
- A display capable of **120 Hz** (or 80 / 160 / 240 Hz) for true 40 Hz stimulation

---

## Build, Test & Run

```bash
# Run unit tests
swift test

# Build the standalone macOS menu bar app bundle (Flasher40Hz.app)
./scripts/build_app.sh

# Launch the app
open Flasher40Hz.app
```

To install permanently, drag `Flasher40Hz.app` into `/Applications`.

---

## Project Structure

```text
Sources/
  Flasher40HzCore/
    FlickerTiming.swift         # Refresh-rate schedule math & Kelvin-to-RGB conversion
    AudioPulseSynthesis.swift   # 40 Hz 1 ms click & soft-tone sample synthesis
  Flasher40Hz/
    AppDelegate.swift           # Menu bar status item, popover lifecycle, session timer
    AudioPulseEngine.swift      # AVAudioEngine onset-synced pulse generator
    DisplayInfo.swift           # Connected display & refresh-rate detection
    FlickerConfig.swift         # Persistent app state (UserDefaults)
    GlobalHotKey.swift          # Carbon system-wide hotkeys (`, ⌘⌥F, ⌘⌥Esc)
    MenuBarPopoverView.swift    # SwiftUI menu bar control panel
    MetalFlickerView.swift      # CAMetalLayer + CADisplayLink VSync-locked renderer
    OverlayWindowController.swift # Multi-monitor borderless overlay manager
    main.swift                  # App entry point
Tests/
  Flasher40HzTests/
    TimingMathTests.swift       # Unit tests for schedules, color temp, and audio synthesis
scripts/
  build_app.sh                  # Builds release binary, AppIcon.icns, and Flasher40Hz.app
```

---

## Medical & Legal Disclaimer

**This software is NOT a medical application or medical device and has NOT been evaluated, cleared, or approved by the U.S. Food and Drug Administration (FDA), the European Medicines Agency (EMA), or any other regulatory body.**

- Flasher 40 Hz is an independent, open-source software project provided solely for educational, research, and personal experimental purposes.
- It is **not** intended to diagnose, treat, cure, mitigate, or prevent Alzheimer's disease, dementia, or any other medical or neurological condition.
- Do **not** use this software as a substitute for professional medical advice, diagnosis, or treatment. Always consult a qualified healthcare professional before starting or modifying any health-related intervention.
- **Photosensitive Epilepsy & Health Risk:** 40 Hz flashing light and rhythmic auditory pulses can trigger seizures in individuals with photosensitive epilepsy or other seizure disorders, and may cause eye strain, headaches, dizziness, or discomfort. Discontinue use immediately if you experience any adverse symptoms.
- Use of this software is entirely at your own risk. As stated in the [MIT License](LICENSE), the software is provided "as is", without warranty of any kind, and the authors accept no liability for any harm, injury, or damages arising from its use.

---

## License

This project is licensed under the [MIT License](LICENSE).
