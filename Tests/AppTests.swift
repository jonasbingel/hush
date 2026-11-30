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

/// Counts unregister() calls; IOBluetooth keeps firing a registration until it is unregistered.
final class CountingNotification: BluetoothRegistration {
    var unregisterCount = 0
    func unregister() { unregisterCount += 1 }
}

@MainActor
func disconnectNotificationTests() {
    test("A disconnect unregisters its notification, so registrations can't double on every disconnect") {
        // Regression: 0.1 only dropped the reference. Every registration kept firing and each firing registered
        // a new one, so after 14 disconnects 16384 handlers ran per disconnect and the main thread stalled.
        let controller = HeadphoneController()
        let address = "00:11:22:33:44:55"
        let notification = CountingNotification()
        controller.disconnectNotifications[address] = notification
        controller.basebandDisconnected(address: address)
        equal(notification.unregisterCount, 1, "fired registration must be unregistered")
        check(controller.disconnectNotifications[address] == nil, "and forgotten")
    }
}
