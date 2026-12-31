import Foundation

/// Pauses and resumes the Mac when the headphones' own play/pause link to it has died (ADR 0012).
///
/// The headphones set up that link for about 16 s after connecting. If playback starts or stops in the second half of
/// that, they stop sending play and pause to the Mac until they are reconnected. Taps and take-off still arrive on
/// Hush's channel, so Hush carries them out. On a working link the Mac already did what the headphones report, and
/// Hush does nothing.
@MainActor
final class PlayPauseBackup {
    /// Seconds, measured on a WH-1000XM6.
    struct Timing {
        /// Until then the headphones hold taps back and deliver them themselves.
        var linkSetup = 17.0
        /// A working link carries a tap to the Mac in 0.2 s, and a change on the Mac to the headphones in 0.8 s.
        var settle = 0.5, confirm = 1.0
        /// If the headphones report Hush's own play or pause back within this time, the link works after all.
        var linkEcho = 2.0
        /// Taking the headphones off can also change the reported play state. That is not a tap.
        var wearEcho = 1.0
    }

    private(set) var linkIsDead = false
    private let timing: Timing
    private let macIsSource: () -> Bool
    private let pausesWhenTakenOff: () -> Bool
    private let macIsPlaying: () async -> Bool?
    private let setMacPlaying: (Bool) -> Void

    private let setupEnds: Date
    private var headphonesSayPlaying: Bool?
    private var inCall = false
    private var pausedByTakeOff = false
    private var lastWearChange = Date.distantPast
    private var lastSent: (playing: Bool, at: Date)?
    private var task: Task<Void, Never>?

    init(timing: Timing = Timing(), macIsSource: @escaping () -> Bool, pausesWhenTakenOff: @escaping () -> Bool,
         macIsPlaying: @escaping () async -> Bool?, setMacPlaying: @escaping (Bool) -> Void) {
        self.timing = timing
        self.macIsSource = macIsSource
        self.pausesWhenTakenOff = pausesWhenTakenOff
        self.macIsPlaying = macIsPlaying
        self.setMacPlaying = setMacPlaying
        setupEnds = Date().addingTimeInterval(timing.linkSetup)
        compare(after: timing.linkSetup)
    }

    func stop() { task?.cancel() }

    /// Takes every table 1 message from the headphones.
    func handle(_ payload: [UInt8]) {
        guard payload.count >= 4 else { return }
        switch (payload[0], payload[1], payload[2]) {
        case (0xA3, 0x01, _), (0xA5, 0x01, _):
            let before = headphonesSayPlaying, wasInCall = inCall
            // The last byte says whether the microphone is in use (a call or dictation). Polled answers can lag behind.
            if payload[0] == 0xA5 { inCall = payload.count > 4 && payload[4] != 0x00 }
            switch PlaybackStatus(rawValue: payload[3]) {
            case .playing: headphonesSayPlaying = true
            case .paused: headphonesSayPlaying = false
            default: headphonesSayPlaying = nil; return
            }
            guard Date() >= setupEnds, Date().timeIntervalSince(lastWearChange) > timing.wearEcho else { return }
            if payload[0] == 0xA5 {
                // Without a new play state it only announced a call or dictation. That is not a tap.
                if headphonesSayPlaying != before, !inCall, !wasInCall { playStateChanged() }
            } else if task == nil, !linkIsDead { // 0xA3 only answers Hush's own query, so it is never a tap
                compare()
            }
        case (0xF5, 0x10, 0x01):
            lastWearChange = Date()
            guard Date() >= setupEnds else { return }
            if payload[3] == 0x00 { putOn() } else { takenOff() }
        default:
            break
        }
    }

    private func playStateChanged() {
        guard linkIsDead else { return compare(thenSend: headphonesSayPlaying) }
        if let lastSent, lastSent.playing == headphonesSayPlaying, Date().timeIntervalSince(lastSent.at) < timing.linkEcho {
            linkIsDead = false
            return
        }
        // Nothing from the Mac reaches the headphones, so this was a tap. Their idea of the play state can be the
        // wrong way round; the Mac's own state decides.
        run { [weak self] in
            guard let self, let playing = await self.macIsPlaying(), !Task.isCancelled, self.macIsSource() else { return }
            self.pausedByTakeOff = false
            self.send(!playing)
        }
    }

    /// Headphones and Mac that keep disagreeing mean the link is dead.
    private func compare(after delay: Double = 0, thenSend wanted: Bool? = nil) {
        run { [weak self, timing] in
            for pause in [delay + timing.settle, timing.confirm] {
                try? await Task.sleep(for: .seconds(pause))
                guard let self, !Task.isCancelled, let playing = await self.macIsPlaying(), !Task.isCancelled,
                      let reported = self.headphonesSayPlaying, reported != playing, self.macIsSource() else { return }
            }
            self?.linkIsDead = true
            if let wanted { self?.send(wanted) }
        }
    }

    private func takenOff() {
        guard pausesWhenTakenOff() else { return }
        let delay = linkIsDead ? 0 : timing.settle + timing.confirm
        run { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled, await self.macIsPlaying() == true, !Task.isCancelled, self.macIsSource() else { return }
            self.linkIsDead = true
            self.pausedByTakeOff = true
            self.send(false)
        }
    }

    private func putOn() {
        task?.cancel()
        task = nil
        guard pausedByTakeOff else { return }
        pausedByTakeOff = false
        if macIsSource() { send(true) }
    }

    private func send(_ playing: Bool) {
        lastSent = (playing, Date())
        setMacPlaying(playing)
    }

    /// One reaction at a time; a newer message replaces it.
    private func run(_ body: @escaping @MainActor () async -> Void) {
        task?.cancel()
        task = Task { [weak self] in
            await body()
            if !Task.isCancelled { self?.task = nil }
        }
    }
}

/// The Mac's play state through Apple's private MediaRemote framework; macOS has no public way. If a macOS update
/// removes any of it, `isPlaying` returns nil and the backup stays idle.
enum MacPlayback {
    static func set(playing: Bool) {
        typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
        guard let library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
              let send = dlsym(library, "MRMediaRemoteSendCommand") else { return }
        _ = unsafeBitCast(send, to: Send.self)(playing ? 0 : 1, nil)
    }

    /// macOS answers this only for Apple's own programs (others always read "not playing"), hence `osascript`.
    static func isPlaying() async -> Bool? {
        let script = """
        ObjC.import('Foundation'); \
        $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load; \
        String($.NSClassFromString('MRNowPlayingRequest').localIsPlaying)
        """
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), output = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-l", "JavaScript", "-e", script]
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return continuation.resume(returning: nil) }
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if process.isRunning { process.terminate() } }
                let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                continuation.resume(returning: Bool(text.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
        }
    }
}
