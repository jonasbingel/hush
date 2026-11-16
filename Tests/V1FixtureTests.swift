import Foundation

@MainActor
func v1FixtureTests() {
    test("WH-1000XM3 fw 4.5.2 recording (libmdr) parses into the expected V1 state") {
        let state = DeviceState()
        let driver = V1Driver(link: MDRLink(transport: nil), state: state)
        let frames = try loadFixture("wh1000xm3-fw452.txt")
        check(frames.count > 80, "fixture too small: \(frames.count)")
        frames.forEach(driver.handle)

        equal(state.modelName, "WH-1000XM3")
        equal(state.firmware, "4.5.2")
        let noise = state.capabilities.noise
        equal(noise?.modes, [.noiseCancelling, .windReduction, .ambient, .off])
        equal(noise?.supportsVoiceFocus, true)
        equal(state.capabilities.equalizer?.bandCount, 5)
        equal(state.capabilities.equalizer?.hasClearBass, true)
        equal(state.capabilities.equalizer?.bandRange, -10...10)
        check(state.capabilities.equalizer?.presets.contains { $0.id == 0xA0 } == true, "Manual preset listed")
        equal(state.equalizer?.presetID, 0x00)
        equal(state.equalizer?.bands, [0, 0, 0, 0, 0])
        equal(state.equalizer?.clearBass, 0)
        equal(state.noise?.mode, .noiseCancelling)
        equal(state.codec, .ldac)
        equal(state.nowPlaying.volume, 24, "last NTFY volume (A9 01 20 18) wins")
        equal(state.autoPowerOff, 0x00)
        equal(state.capabilities.autoPowerOffOptions.map(\.id), [0x00, 0x01, 0x02, 0x03, 0x11])
        equal(state.setting(slot: 0xD2)?.value, true, "touch panel on")
    }
}
