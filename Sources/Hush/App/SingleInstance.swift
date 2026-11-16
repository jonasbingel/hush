import AppKit

/// Only one Hush at a time: a second launch (a new version, or a copy opened from Downloads) quits the older
/// ones, which would otherwise add a second menu bar item and open a second control channel to the headphones.
/// Ported from Dayline (ADR-25 there); see docs/adr/0011-single-instance.md.
@MainActor enum SingleInstance {
    static func quitOthers() {
        let me = NSRunningApplication.current
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.jonasbingel.Hush")
            .filter {
                $0.processIdentifier != me.processIdentifier
                    && isOlder(launch: $0.launchDate, pid: $0.processIdentifier, than: me.launchDate, pid: me.processIdentifier)
            }
        guard !others.isEmpty else { return }
        others.forEach { $0.terminate() }
        // Wait until they are gone, so their RFCOMM channel is closed before ours opens; force it after 2 s.
        func wait(_ seconds: TimeInterval) {
            let deadline = Date().addingTimeInterval(seconds)
            while others.contains(where: { !$0.isTerminated }), Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
        wait(2)
        others.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
        wait(1)
    }

    /// The newest launch wins. Only older copies are quit, so two copies started at the same moment don't quit
    /// each other: equal launch dates fall back to the lower pid.
    nonisolated static func isOlder(launch: Date?, pid: pid_t, than myLaunch: Date?, pid myPid: pid_t) -> Bool {
        let mine = myLaunch ?? .distantFuture, theirs = launch ?? .distantPast
        return theirs != mine ? theirs < mine : pid < myPid
    }
}
