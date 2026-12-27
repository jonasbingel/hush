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

@MainActor
func reconnectTests() {
    test("A channel closed while still connecting frees the connect slot, so Hush can reconnect") {
        // Regression: the headphones closed the channel 57 ms after it opened. The stale connectTask was never
        // cleared, every retry saw "already connecting" and Hush stayed disconnected until relaunched.
        let controller = HeadphoneController()
        controller.selectedAddress = nil // keeps the test away from IOBluetooth
        controller.connectTask = Task { try? await Task.sleep(for: .seconds(60)) }
        controller.linkClosed(TransportError.closedByRemote)
        check(!controller.isConnecting, "the dead attempt must not block the next one")
    }
    test("Repeated closes back off and then stop, instead of retrying every second forever") {
        let controller = HeadphoneController()
        controller.selectedAddress = nil
        controller.reconnectExpectedUntil = .distantFuture
        controller.reconnectAttempt = 3
        controller.linkClosed(TransportError.closedByRemote)
        equal(controller.reconnectAttempt, 4, "a close during a retry uses up the retry budget")
        controller.reconnectAttempt = HeadphoneController.reconnectDelays.count
        controller.linkClosed(TransportError.closedByRemote)
        equal(controller.phase, .waiting(controller.selectedName), "out of retries: stop, don't show Reconnecting forever")
    }
    test("The first retry waits until macOS has finished a disconnect") {
        // Regression: after Disconnect in System Settings the Bluetooth link stayed up for up to 2.5 s. Hush retried
        // after 1 s, saw it as connected and reopened its channel, which pulled the headphones straight back.
        check(HeadphoneController.reconnectDelays[0] >= 4, "got \(HeadphoneController.reconnectDelays[0]) s")
    }
}
