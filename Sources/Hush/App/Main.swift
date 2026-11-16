import AppKit

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--probe") {
            // Headless hardware diagnostics (see ProbeRunner). Launch via `open -n -W Hush.app --args --probe`
            // so the app, not the terminal, is the Bluetooth-responsible process.
            MainActor.assumeIsolated {
                let app = NSApplication.shared
                let delegate = ProbeAppDelegate()
                app.delegate = delegate
                app.setActivationPolicy(.accessory)
                withExtendedLifetime(delegate) { app.run() }
            }
        } else {
            HushApp.main()
        }
    }
}
