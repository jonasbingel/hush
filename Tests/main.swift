// Hush self-check runner. SwiftPM/XCTest are unavailable with this machine's Command Line Tools
// (docs/adr/0003-build-with-swiftc.md), so tests are plain functions compiled together with the app sources.
// Run: scripts/test.sh
import Foundation

nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var checks = 0
nonisolated(unsafe) var currentTest = ""

func check(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String = "", file: String = #fileID, line: Int = #line) {
    checks += 1
    if !condition() {
        failures += 1
        print("  FAIL \(currentTest) — \(file):\(line) \(message())")
    }
}

func equal<T: Equatable>(_ actual: T, _ expected: T, _ message: String = "", file: String = #fileID, line: Int = #line) {
    check(actual == expected, "\(message) expected \(expected), got \(actual)", file: file, line: line)
}

@MainActor
func test(_ name: String, _ body: () throws -> Void) {
    currentTest = name
    let before = failures
    do { try body() } catch {
        failures += 1
        print("  FAIL \(name) — threw \(error)")
    }
    print("\(failures == before ? "ok  " : "FAIL") \(name)")
}

MainActor.assumeIsolated {
    framingTests()
    v2FixtureTests()
    v1FixtureTests()
    v1RegressionTests()
    v2RegressionTests()
    presetTests()
    matcherTests()
    appTests()
    disconnectNotificationTests()
    reconnectTests()
    playPauseBackupTests()
}

print("\n\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
