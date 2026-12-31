import Foundation

/// A Mac and a headset around `PlayPauseBackup`, with the real delays shortened 10 times.
@MainActor
private final class Bench {
    var playing: Bool?
    var sent: [Bool] = []
    var macIsSource = true
    var autoPause = true
    /// A working link tells the headset about every change on the Mac.
    var linkWorks = false
    var backup: PlayPauseBackup!

    init(playing: Bool?, pastSetup: Bool = true) {
        self.playing = playing
        backup = PlayPauseBackup(
            timing: .init(linkSetup: pastSetup ? 0 : 0.4, settle: 0.05, confirm: 0.1, linkEcho: 0.2, wearEcho: 0.1),
            macIsSource: { [unowned self] in macIsSource }, pausesWhenTakenOff: { [unowned self] in autoPause },
            macIsPlaying: { [unowned self] in self.playing },
            setMacPlaying: { [unowned self] in sent.append($0); setMac($0) })
    }

    func setMac(_ on: Bool) {
        guard playing != on else { return }
        playing = on
        if linkWorks { DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { MainActor.assumeIsolated { self.status(on) } } }
    }
    func status(_ playing: Bool) { backup.handle([0xA5, 0x01, 0x00, playing ? 0x01 : 0x02, 0x00]) }
    func polled(_ playing: Bool) { backup.handle([0xA3, 0x01, 0x00, playing ? 0x01 : 0x02, 0x00]) }
    func worn(_ on: Bool) { backup.handle([0xF5, 0x10, 0x01, on ? 0x00 : 0x01]) }
    func wait(_ seconds: Double = 0.3) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
}

// Regression, 27 Dec 2026: starting the video 8 to 16 s after connecting made the WH-1000XM6 stop sending play and pause to
// the Mac until it was reconnected. Taps and take-off still arrived on Hush's channel, with the payloads used here.
@MainActor
func playPauseBackupTests() {
    test("Dead link: a double-tap pauses the Mac, the next one resumes it") {
        let b = Bench(playing: true)
        b.status(false); b.wait()
        equal(b.sent, [false], "first tap")
        check(b.backup.linkIsDead)
        b.status(true); b.wait()
        equal(b.sent, [false, true], "second tap")
    }
    test("Dead link: the first tap works although the headphones think the Mac is paused") {
        // Recorded: the headphones said paused while the video played, so the first tap reported "playing".
        let b = Bench(playing: true)
        b.polled(false); b.wait()
        equal(b.sent, [], "a mismatch alone changes nothing")
        check(b.backup.linkIsDead)
        b.status(true); b.wait()
        equal(b.sent, [false])
    }
    test("Dead link: taking the headphones off pauses, putting them back on resumes") {
        let b = Bench(playing: true)
        b.worn(false); b.wait()
        equal(b.sent, [false], "taken off")
        b.worn(true); b.wait()
        equal(b.sent, [false, true], "put back on")
    }
    test("Dead link: a play state sent along with the take-off is not a second tap") {
        let b = Bench(playing: true)
        b.polled(false); b.wait()
        b.worn(false); b.wait(0.02); b.status(false); b.wait()
        equal(b.sent, [false])
        b.worn(true); b.wait(0.02); b.status(true); b.wait()
        equal(b.sent, [false, true])
    }
    test("Take-off does nothing when the setting is off, or when nothing was playing") {
        let off = Bench(playing: true)
        off.autoPause = false
        off.worn(false); off.wait(); off.worn(true); off.wait()
        equal(off.sent, [], "setting off")
        let idle = Bench(playing: false)
        idle.worn(false); idle.wait(); idle.worn(true); idle.wait()
        equal(idle.sent, [], "nothing playing")
    }
    test("Dead link: starting and ending dictation or a call is not a tap") {
        // Regression, 31 Dec 2026: the last byte says whether the microphone is in use. Hush took its change for a tap
        // and restarted a paused video whenever dictation started or ended.
        for playing in [false, true] {
            let b = Bench(playing: playing)
            b.polled(!playing); b.wait()
            check(b.backup.linkIsDead)
            let state: UInt8 = playing ? 0x02 : 0x01
            b.backup.handle([0xA5, 0x01, 0x00, state, 0x01]); b.wait()
            equal(b.sent, [], "dictation started, Mac playing: \(playing)")
            b.backup.handle([0xA5, 0x01, 0x00, state, 0x00]); b.wait()
            equal(b.sent, [], "dictation ended, Mac playing: \(playing)")
            b.status(playing); b.wait()
            equal(b.sent, [!playing], "a real tap afterwards still works")
        }
    }
    test("A play state that changes together with or during a call is not a tap") {
        let b = Bench(playing: true)
        b.polled(false); b.wait()
        b.backup.handle([0xA5, 0x01, 0x00, 0x01, 0x01]); b.wait()
        b.backup.handle([0xA5, 0x01, 0x00, 0x02, 0x01]); b.wait()
        b.backup.handle([0xA5, 0x01, 0x00, 0x01, 0x00]); b.wait()
        equal(b.sent, [])
    }
    test("Working link: taps, take-off and changes on the Mac are left alone") {
        let b = Bench(playing: true)
        b.linkWorks = true
        b.status(false); b.setMac(false); b.wait()            // tap, delivered by the headphones themselves
        b.setMac(true); b.wait()                               // Space key in the browser
        b.worn(false); b.setMac(false); b.wait()
        b.worn(true); b.setMac(true); b.wait()
        equal(b.sent, [])
        check(!b.backup.linkIsDead)
    }
    test("A link wrongly taken for dead is noticed at once and never makes play and pause alternate") {
        let b = Bench(playing: true)
        b.polled(false); b.wait()
        b.linkWorks = true
        b.status(true); b.wait(1)
        check(b.sent.count <= 1, "sent \(b.sent)")
        check(!b.backup.linkIsDead)
    }
    test("Nothing is sent while the headphones are still setting up play/pause") {
        // They hold taps back until about 16 s after connecting and then deliver them themselves.
        let b = Bench(playing: true, pastSetup: false)
        b.polled(false); b.status(false); b.worn(false); b.wait(0.3)
        equal(b.sent, [])
        check(!b.backup.linkIsDead)
        b.status(true); b.wait(0.4)
        check(!b.backup.linkIsDead, "in step again when setup ended")
    }
    test("Taps meant for the phone, and an unreadable Mac state, change nothing") {
        let phone = Bench(playing: false)
        phone.macIsSource = false
        phone.status(true); phone.wait(); phone.worn(false); phone.wait()
        equal(phone.sent, [], "phone is playing")
        let unknown = Bench(playing: nil)
        unknown.status(false); unknown.wait(); unknown.worn(false); unknown.wait()
        equal(unknown.sent, [], "state unknown")
    }
    test("Short or unrelated messages are ignored") {
        let b = Bench(playing: true)
        for p: [UInt8] in [[], [0xA5], [0xA5, 0x01, 0x00], [0xF5, 0x10, 0x01], [0xF5, 0x01, 0x01, 0x01], [0xA5, 0x01, 0x00, 0x00, 0x00]] { b.backup.handle(p) }
        b.wait()
        equal(b.sent, [])
    }
}
