import Foundation

@MainActor
func appTests() {
    test("Single instance: the newest launch wins, ties go to the higher pid") {
        let early = Date(timeIntervalSince1970: 100), late = Date(timeIntervalSince1970: 200)
        check(SingleInstance.isOlder(launch: early, pid: 900, than: late, pid: 100), "an earlier launch is older, whatever the pid")
        check(!SingleInstance.isOlder(launch: late, pid: 100, than: early, pid: 900), "a later launch is never quit")
        check(SingleInstance.isOlder(launch: early, pid: 100, than: early, pid: 200), "same moment: the lower pid is older")
        check(!SingleInstance.isOlder(launch: early, pid: 200, than: early, pid: 100), "so the two copies don't quit each other")
        check(SingleInstance.isOlder(launch: nil, pid: 900, than: late, pid: 100), "an unknown launch date counts as older")
    }
}
