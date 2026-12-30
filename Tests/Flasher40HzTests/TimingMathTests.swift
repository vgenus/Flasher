import Testing
@testable import Flasher40HzCore

@Test("120 Hz supports 67% and 33% exact 40 Hz schedules")
func test120HzSchedules() {
    let bright = FlickerSchedule.compute(refreshRateHz: 120, dutyPreference: .bright67)
    #expect(bright.isExact40Hz)
    #expect(bright.framesPerCycle == 3)
    #expect(bright.onFramesPerCycle == 2)
    #expect(bright.offFramesPerCycle == 1)
    #expect(bright.dutyCyclePercent == 67)

    // Verify repeating 3-frame pattern: ON, ON, OFF, ON, ON, OFF
    let pattern = (0..<6).map { bright.isFrameOn(frameIndex: Int64($0), targetTimestamp: 0) }
    #expect(pattern == [true, true, false, true, true, false])

    let dark = FlickerSchedule.compute(refreshRateHz: 120, dutyPreference: .dark33)
    #expect(dark.isExact40Hz)
    #expect(dark.framesPerCycle == 3)
    #expect(dark.onFramesPerCycle == 1)
    #expect(dark.offFramesPerCycle == 2)
    #expect(dark.dutyCyclePercent == 33)

    let darkPattern = (0..<6).map { dark.isFrameOn(frameIndex: Int64($0), targetTimestamp: 0) }
    #expect(darkPattern == [true, false, false, true, false, false])
}

@Test("80, 160, and 240 Hz produce exact 50% duty cycle at 40 Hz")
func testExact50PercentMultiples() {
    for rate in [80, 160, 240] {
        let s = FlickerSchedule.compute(refreshRateHz: rate, dutyPreference: .bright67)
        #expect(s.isExact40Hz)
        #expect(s.framesPerCycle == rate / 40)
        #expect(s.onFramesPerCycle == s.offFramesPerCycle)
        #expect(abs(s.dutyCycle - 0.5) < 1e-9)
    }
}

@Test("Non-multiples of 40 Hz are flagged as aliased")
func testUnsupportedRefreshRates() {
    for rate in [30, 40, 60, 75, 144] {
        let s = FlickerSchedule.compute(refreshRateHz: rate, dutyPreference: .bright67)
        #expect(!s.isExact40Hz)
    }
}

@Test("Kelvin-to-RGB produces expected warm-neutral white at 4250K")
func testKelvinToRGBStudyRange() {
    // 4250K (Aguilera et al. 2025 uses 4000-4500K warm-neutral white)
    let rgb = kelvinToRGB(4250)
    #expect(abs(rgb.r - 1.0) < 1e-6)
    #expect(rgb.g > 0.75 && rgb.g < 0.92)
    #expect(rgb.b > 0.55 && rgb.b < 0.80)

    // 6500K daylight should be nearly neutral white
    let daylight = kelvinToRGB(6500)
    #expect(daylight.r > 0.95)
    #expect(daylight.g > 0.95)
    #expect(daylight.b > 0.95)
}

@Test("40 Hz study click pulse is 1 ms every 25 ms, onset-aligned, and zero-mean")
func testStudyClickAudioPulse() {
    let sampleRate = 48_000.0
    let samplesPerCycle = Int(sampleRate / kTargetFlickerHz) // 1200 samples = 25 ms
    let expectedHighSamples = Int(sampleRate * 0.001)        // 48 samples = 1 ms

    var highCount = 0
    var sum = 0.0
    for i in 0..<samplesPerCycle {
        let t = Double(i) / sampleRate
        let s = AudioPulseSynthesizer.sample(at: t, style: .studyClick, gain: 1.0)
        if s > 0 { highCount += 1 }
        sum += Double(s)
    }

    #expect(highCount == expectedHighSamples)
    // AC-coupled zero-mean check over one full 25 ms period
    #expect(abs(sum / Double(samplesPerCycle)) < 1e-5)

    // Onset alignment: high at t = 0.000 s and t = 0.025 s, low at t = 0.0015 s
    #expect(AudioPulseSynthesizer.sample(at: 0.0, style: .studyClick, gain: 1.0) > 0.9)
    #expect(AudioPulseSynthesizer.sample(at: 0.025, style: .studyClick, gain: 1.0) > 0.9)
    #expect(AudioPulseSynthesizer.sample(at: 0.0015, style: .studyClick, gain: 1.0) < 0.0)
}

@Test("Soft 1 ms tone burst is active only inside the first 1 ms of each 25 ms cycle")
func testSoftToneAudioPulse() {
    // Silent during the 24 ms inter-stimulus interval
    #expect(AudioPulseSynthesizer.sample(at: 0.002, style: .softTone, gain: 1.0) == 0)
    #expect(AudioPulseSynthesizer.sample(at: 0.0125, style: .softTone, gain: 1.0) == 0)
    // Non-zero inside the 1 ms pulse window (e.g. at 0.25 ms where sin(2π*1000*0.00025) = 1)
    let peak = AudioPulseSynthesizer.sample(at: 0.00025, style: .softTone, gain: 1.0)
    #expect(peak > 0.4)
}
