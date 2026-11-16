import Foundation

// MARK: - Framing

@MainActor
func framingTests() {
    test("MDR frame encodes a known vector") {
        // GET protocol info, table 1, sequence 0: checksum = 0x0C + 0x02 = 0x0E.
        let frame = MDRFrame(type: .dataMdr, sequence: 0, payload: [0x00, 0x00])
        equal(frame.encoded(), [0x3E, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x0E, 0x3C])
    }

    test("Marker bytes are escaped and round-trip") {
        let frame = MDRFrame(type: .dataMdrNo2, sequence: 1, payload: [0x3C, 0x3D, 0x3E, 0x10])
        let wire = frame.encoded()
        let body = Array(wire.dropFirst().dropLast())
        check(!body.contains(0x3C) && !body.contains(0x3E), "unescaped marker in body \(wire.hex)")
        check(wire.hex.contains("3D 2C 3D 2D 3D 2E"), "escape sequence missing in \(wire.hex)")
        let decoded = try MDRFrame.decode(body: wire[1..<(wire.count - 1)])
        equal(decoded, frame)
    }

    test("Assembler handles split, coalesced and garbage input") {
        var assembler = MDRFrameAssembler()
        let a = MDRFrame(type: .dataMdr, sequence: 0, payload: [0x67, 0x19, 0x01]).encoded()
        let b = MDRFrame(type: .ack, sequence: 1, payload: []).encoded()
        var outputs = assembler.append([0x00, 0xFF] + Array(a.prefix(4)))
        equal(outputs.count, 0, "partial frame must wait")
        outputs = assembler.append(Array(a.dropFirst(4)) + b)
        equal(outputs.count, 2)
        if case .frame(let first, _)? = outputs.first { equal(first.payload, [0x67, 0x19, 0x01]) } else { check(false, "first output not a frame") }
        if case .frame(let second, _)? = outputs.last { equal(second.type, .ack) } else { check(false, "second output not a frame") }
    }

    test("Bad checksum is reported, not delivered") {
        var assembler = MDRFrameAssembler()
        var wire = MDRFrame(type: .dataMdr, sequence: 0, payload: [0x01]).encoded()
        wire[wire.count - 2] &+= 1
        let outputs = assembler.append(wire)
        if case .malformed? = outputs.first {} else { check(false, "expected malformed, got \(outputs)") }
    }
}

// MARK: - WH-1000XM6 recorded session

@MainActor
func loadFixture(_ name: String) throws -> [MDRFrame] {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name)")
    return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").compactMap { line in
        guard !line.hasPrefix("#") else { return nil }
        let parts = line.split(separator: " ")
        guard let table = parts.first else { return nil }
        let payload = parts.dropFirst().compactMap { UInt8($0, radix: 16) }
        return MDRFrame(type: table == "MDR2" ? .dataMdrNo2 : .dataMdr, sequence: 0, payload: payload)
    }
}

@MainActor
func v2FixtureTests() {
    test("XM6 fw 3.1.5 recording parses into the expected state") {
        let state = DeviceState()
        let driver = V2Driver(link: MDRLink(transport: nil), state: state)
        let frames = try loadFixture("wh1000xm6-fw315.txt")
        check(frames.count > 30, "fixture too small: \(frames.count)")
        frames.forEach(driver.handle)

        equal(state.modelName, "WH-1000XM6")
        equal(state.firmware, "3.1.5")
        check(state.supportFunctions.contains(0x25) && state.supportFunctions.contains(0xEB), "function list")
        equal(state.capabilities.equalizer?.bandCount, 10)
        equal(state.capabilities.equalizer?.bandRange, -6...6)
        check(state.capabilities.equalizer?.presets.contains { $0.id == 0xA0 } == true, "Manual preset listed")
        equal(state.equalizer?.presetID, 0xA1)
        equal(state.equalizer?.bands, [0, -1, -2, -2, -1, 0, 1, 2, 1, 1])
        equal(state.noise?.mode, .ambient)
        equal(state.noise?.ambientLevel, 1)
        equal(state.noise?.focusOnVoice, false)
        equal(state.listeningMode, .standard)
        equal(state.upscaling?.enabled, true)
        equal(state.speakToChat?.enabled, false)
        equal(state.autoPowerOff, 0x10)
        equal(state.battery.main?.level, 79)
        equal(state.codec, .aac)
        equal(state.nowPlaying.volume, 17)
    }
}

@MainActor
func v2RegressionTests() {
    test("V2 auto power off options come from POWER_RET_CAPABILITY") {
        let state = DeviceState()
        state.supportFunctions = [0x25]
        let driver = V2Driver(link: MDRLink(transport: nil), state: state)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0x21, 0x05, 0x02, 0x10, 0x11]))
        equal(state.capabilities.autoPowerOffOptions.map(\.id), [0x10, 0x11])
        // A capability reply for the other type must not replace it.
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0x21, 0x04, 0x01, 0x00]))
        equal(state.capabilities.autoPowerOffOptions.map(\.id), [0x10, 0x11])
    }

    test("V2 on/off encoding is inverted (00 = on)") {
        let state = DeviceState()
        let driver = V2Driver(link: MDRLink(transport: nil), state: state)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xF7, 0x0C, 0x00, 0x01]))
        equal(state.speakToChat?.enabled, true)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xF7, 0x01, 0x01]))
        equal(state.autoPause, false)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xE7, 0x09, 0x00, 0x02]))
        equal(state.listeningMode, .backgroundMusic(.large))
    }
}

// MARK: - WH-1000XM4 (protocol V1) regressions from the libmdr / Gadgetbridge cross-check

@MainActor
func v1RegressionTests() {
    test("V1 auto power off writes the select-time byte like Gadgetbridge") {
        equal(V1Driver.autoPowerOffPayload(0x00), [0xF8, 0x04, 0x01, 0x00, 0x00])
        equal(V1Driver.autoPowerOffPayload(0x02), [0xF8, 0x04, 0x01, 0x02, 0x02])
        equal(V1Driver.autoPowerOffPayload(0x10), [0xF8, 0x04, 0x01, 0x10, 0x00])
        equal(V1Driver.autoPowerOffPayload(0x11), [0xF8, 0x04, 0x01, 0x11, 0x00])
    }

    test("V1 Speak-to-Chat ignores preview-mode frames") {
        let state = DeviceState()
        let driver = V1Driver(link: MDRLink(transport: nil), state: state)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xF7, 0x05, 0x01, 0x01]))
        equal(state.speakToChat?.enabled, true)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xF9, 0x05, 0x02, 0x00]))
        equal(state.speakToChat?.enabled, true, "PREVIEW_MODE_ON_OFF must not switch it off")
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xF9, 0x05, 0x01, 0x00]))
        equal(state.speakToChat?.enabled, false)
    }

    test("V1 noise parse honours the NC setting type") {
        let state = DeviceState()
        let driver = V1Driver(link: MDRLink(transport: nil), state: state)
        // XM4 (dual/single/off): 01 = wind reduction.
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0x67, 0x02, 0x11, 0x02, 0x01, 0x01, 0x00, 0x00]))
        equal(state.noise?.mode, .windReduction)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0x67, 0x02, 0x11, 0x02, 0x00, 0x01, 0x01, 0x0A]))
        equal(state.noise?.mode, .ambient)
        equal(state.noise?.ambientLevel, 10)
        equal(state.noise?.focusOnVoice, true)
        // ON_OFF type: any non-zero value is noise canceling.
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0x67, 0x02, 0x11, 0x00, 0x01, 0x01, 0x00, 0x00]))
        equal(state.noise?.mode, .noiseCancelling)
        driver.handle(MDRFrame(type: .dataMdr, sequence: 0, payload: [0x67, 0x02, 0x00, 0x02, 0x02, 0x01, 0x00, 0x00]))
        equal(state.noise?.mode, .off)
    }

    test("V1 noise payloads for the XM4") {
        let state = DeviceState()
        let driver = V1Driver(link: MDRLink(transport: nil), state: state)
        let cap = NoiseControlCapability(modes: [.noiseCancelling, .windReduction, .ambient, .off], ambientRange: 1...20,
                                         supportsVoiceFocus: true, supportsAutoAmbient: false)
        state.noise = NoiseControl(mode: .noiseCancelling, ambientLevel: 20, focusOnVoice: false)
        equal(driver.noisePayload(NoiseControl(mode: .ambient, ambientLevel: 10, focusOnVoice: true), capability: cap, dragging: false),
              [0x68, 0x02, 0x11, 0x02, 0x00, 0x01, 0x01, 0x0A])
        equal(driver.noisePayload(NoiseControl(mode: .ambient, ambientLevel: 7, focusOnVoice: false), capability: cap, dragging: true),
              [0x68, 0x02, 0x10, 0x02, 0x00, 0x01, 0x00, 0x07])
        equal(driver.noisePayload(NoiseControl(mode: .windReduction, ambientLevel: 20, focusOnVoice: false), capability: cap, dragging: false),
              [0x68, 0x02, 0x11, 0x02, 0x01, 0x01, 0x00, 0x00])
        equal(driver.noisePayload(NoiseControl(mode: .off, ambientLevel: 20, focusOnVoice: false), capability: cap, dragging: false),
              [0x68, 0x02, 0x00, 0x02, 0x02, 0x01, 0x00, 0x00])
        state.noise = NoiseControl(mode: .off, ambientLevel: 20, focusOnVoice: false, lastActiveMode: .noiseCancelling)
        equal(driver.noisePayload(NoiseControl(mode: .noiseCancelling, ambientLevel: 20, focusOnVoice: false), capability: cap, dragging: false),
              [0x68, 0x02, 0x01, 0x02, 0x02, 0x01, 0x00, 0x00], "switching on from off uses effect ON")
        state.v1NcSettingType = 0x00
        state.noise = NoiseControl(mode: .ambient, ambientLevel: 5, focusOnVoice: false)
        equal(driver.noisePayload(NoiseControl(mode: .noiseCancelling, ambientLevel: 5, focusOnVoice: false), capability: cap, dragging: false),
              [0x68, 0x02, 0x11, 0x00, 0x01, 0x01, 0x00, 0x00], "ON_OFF type encodes NC as 01")
    }
}

// MARK: - Reply correlation and volume (from Open Sound Connect's regression tests)

@MainActor
func matcherTests() {
    test("Track replies cannot confirm volume") {
        let matcher = MDRLink.Matcher(.dataMdr, 0xA7, 0x01, detail: 0x20)
        check(matcher.matches(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xA7, 0x01, 0x20, 16])))
        check(!matcher.matches(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xA7, 0x01, 0x00, 0x02, 0])))
        check(!matcher.matches(MDRFrame(type: .dataMdr, sequence: 0, payload: [0xA7, 0x01])))
        check(!matcher.matches(MDRFrame(type: .dataMdrNo2, sequence: 0, payload: [0xA7, 0x01, 0x20, 16])))
    }

    test("Volume rounding is an adjustment, mute must match exactly") {
        let state = DeviceState()
        state.nowPlaying.volume = 16
        equal(DeviceChange.volume(17).isReflected(in: state), false)
        check(DeviceChange.volume(17).adjustment(in: state) != nil)
        equal(DeviceChange.volume(16).isReflected(in: state), true)
        state.nowPlaying.volume = 1
        check(DeviceChange.volume(0).adjustment(in: state) == nil)
    }
}
