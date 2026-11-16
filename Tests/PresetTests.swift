import Foundation

/// A connected XM6-like state: noise, 10-band EQ on Custom 1, listening modes, DSEE, Speak-to-Chat.
@MainActor
func xm6State() -> DeviceState {
    let state = DeviceState()
    var caps = Capabilities()
    caps.noise = NoiseControlCapability(modes: [.noiseCancelling, .ambient, .off], ambientRange: 0...20,
                                        supportsVoiceFocus: true, supportsAutoAmbient: true)
    caps.equalizer = EqualizerCapability(presets: [0x00, 0x30, 0xA0, 0xA1].map { EqualizerPreset(id: $0, name: EqualizerPreset.displayName(for: $0)) },
                                         bandCount: 10, bandRange: -6...6, hasClearBass: false)
    caps.listeningMode = ListeningModeCapability(backgroundMusic: true, cinema: true)
    caps.upscalingName = "DSEE Extreme"
    caps.speakToChat = true
    state.capabilities = caps
    state.capabilitiesKnown = true
    state.noise = NoiseControl(mode: .ambient, ambientLevel: 1, focusOnVoice: false)
    state.equalizer = EqualizerState(presetID: 0xA1, bands: [0, -1, -2, -2, -1, 0, 1, 2, 1, 1], clearBass: nil)
    state.listeningMode = .standard
    state.upscaling = UpscalingState(enabled: true, active: nil)
    state.speakToChat = SpeakToChat(enabled: false)
    return state
}

@MainActor
func presetTests() {
    test("Store always exposes exactly three slots") {
        equal(PresetStore.normalized([]).map(\.id), [0, 1, 2])
        var stray = Preset.defaults[0]
        stray.id = 7
        var blank = Preset.defaults[1]
        blank.name = "   "
        let normalized = PresetStore.normalized([stray, blank])
        equal(normalized.map(\.id), [0, 1, 2])
        equal(normalized[1].name, Preset.defaults[1].name, "blank names fall back to the default")
    }

    test("Capturing the current state yields an active preset that sends nothing") {
        let state = xm6State()
        let preset = Preset.capture(from: state, id: 0, name: "Now", symbol: "music.note")
        equal(preset.equalizer?.bands, [0, -1, -2, -2, -1, 0, 1, 2, 1, 1], "editable preset keeps its bands")
        check(preset.isActive(in: state))
        equal(preset.changes(for: state), [])
    }

    test("Fixed EQ presets are captured without bands") {
        let state = xm6State()
        state.equalizer = EqualizerState(presetID: 0x30, bands: [3, 2, 1, 0, 0, 0, 0, 1, 2, 3], clearBass: nil)
        equal(Preset.capture(from: state, id: 0, name: "x", symbol: "x").equalizer?.bands, nil)
    }

    test("Changes come in a safe order and skip what already matches") {
        let state = xm6State()
        var preset = Preset(id: 0, name: "Movie", symbol: "film")
        preset.listeningMode = .cinema
        preset.noise = .init(mode: .noiseCancelling, ambientLevel: 1, focusOnVoice: false)
        preset.equalizer = .init(presetID: 0xA0, bands: [9, 0, 0, 0, 0, 0, 0, 0, 0, -9], clearBass: 4)
        preset.upscaling = true            // already on → skipped
        preset.speakToChat = true
        let changes = preset.changes(for: state)
        equal(changes.count, 5)
        equal(changes.first, .listeningMode(.cinema), "listening mode goes first (BGM disables the EQ)")
        if case .noise(let value, let dragging)? = changes.dropFirst().first {
            equal(value.mode, .noiseCancelling)
            equal(dragging, false)
        } else { check(false, "second change should be noise, got \(changes)") }
        equal(changes[2], .equalizerPreset(0xA0))
        equal(changes[3], .equalizerBands(bands: [6, 0, 0, 0, 0, 0, 0, 0, 0, -6], clearBass: nil),
              "bands are clamped and Clear Bass dropped on a 10-band headset")
        equal(changes[4], .speakToChat(true))
    }

    test("Switching EQ preset always writes the bands, even if the old preset had the same curve") {
        let state = xm6State() // Custom 1 with curve B
        var preset = Preset(id: 0, name: "Manual B", symbol: "x")
        preset.equalizer = .init(presetID: 0xA0, bands: state.equalizer!.bands, clearBass: nil)
        equal(preset.changes(for: state), [.equalizerPreset(0xA0), .equalizerBands(bands: state.equalizer!.bands, clearBass: nil)])
        state.equalizer?.presetID = 0xA0 // already on Manual with curve B → nothing to send
        equal(preset.changes(for: state), [])
    }

    test("EQ is not captured while the headset reports it unavailable (Background Music)") {
        let state = xm6State()
        state.listeningMode = .backgroundMusic(.middle)
        state.equalizerAvailable = false
        let preset = Preset.capture(from: state, id: 0, name: "BGM", symbol: "x")
        equal(preset.equalizer, nil)
        equal(preset.listeningMode, .backgroundMusic(.middle))
    }

    test("Unsupported fields are skipped, not sent") {
        let state = xm6State()
        var preset = Preset(id: 0, name: "Windy", symbol: "wind")
        preset.noise = .init(mode: .windReduction, ambientLevel: 1, focusOnVoice: false) // XM6 has no wind mode
        preset.equalizer = .init(presetID: 0xA0, bands: [1, 2, 3, 4, 5], clearBass: 0)     // XM4-shaped bands
        preset.equalizer?.presetID = 0xA0
        equal(preset.changes(for: state), [.equalizerPreset(0xA0)])
        state.capabilities.listeningMode = nil
        preset.listeningMode = .cinema
        equal(preset.changes(for: state), [.equalizerPreset(0xA0)])
    }

    test("Ambient level is clamped to the headset's range") {
        let state = xm6State()
        var preset = Preset(id: 0, name: "Loud", symbol: "ear")
        preset.noise = .init(mode: .ambient, ambientLevel: 99, focusOnVoice: true)
        if case .noise(let value, _)? = preset.changes(for: state).first {
            equal(value.ambientLevel, 20)
            equal(value.focusOnVoice, true)
        } else { check(false, "expected a noise change") }
    }

    test("Active detection follows mode, level, EQ and toggles") {
        let state = xm6State()
        check(!Preset.defaults[0].isActive(in: state), "Deep Focus (NC) is not active in ambient")
        state.noise = NoiseControl(mode: .noiseCancelling, ambientLevel: 1, focusOnVoice: false)
        check(Preset.defaults[0].isActive(in: state), "Deep Focus is active once NC is on")
        check(!Preset(id: 0, name: "empty", symbol: "x").isActive(in: state), "an empty preset is never active")
        state.capabilitiesKnown = false
        check(!Preset.defaults[0].isActive(in: state), "nothing is active before capabilities are known")
    }

    test("Presets persist, rename and reset") {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hush-test-\(UUID().uuidString)/presets.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = PresetStore(fileURL: url)
        equal(store.presets, Preset.defaults, "fresh store starts from defaults")
        store.saveCurrent(into: 1, from: xm6State())
        store.rename(1, to: "  A very long preset name that keeps going  ", symbol: "airplane")
        let reloaded = PresetStore(fileURL: url)
        equal(reloaded.presets, store.presets)
        equal(reloaded.presets[1].name.count, 24)
        equal(reloaded.presets[1].symbol, "airplane")
        equal(reloaded.presets[1].equalizer?.presetID, 0xA1)
        reloaded.rename(1, to: "   ")
        equal(reloaded.presets[1].name.count, 24, "blank rename keeps the old name")
        reloaded.reset(1)
        equal(reloaded.presets[1], Preset.defaults[1])
    }

    test("A corrupt presets file falls back to defaults") {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hush-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("{not json".utf8).write(to: url)
        equal(PresetStore(fileURL: url).presets, Preset.defaults)
    }
}
