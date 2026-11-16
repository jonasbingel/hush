import AppKit
import ServiceManagement
import SwiftUI

struct HushApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .background(MenuBarWindowSizing())
                .environment(appDelegate.controller)
                .environment(appDelegate.presets)
        } label: {
            MenuBarIcon(controller: appDelegate.controller)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = HeadphoneController()
    let presets = PresetStore()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--replay"), index + 1 < args.count {
            controller.startReplay(from: URL(fileURLWithPath: args[index + 1]), family: args.contains("--v2") ? .v2 : .v1)
        } else {
            // Before connecting, so an older copy has closed its channel to the headset. Preview and replay runs
            // share the bundle id and must not quit the real app.
            if !args.contains("--preview-window") { SingleInstance.quitOthers() }
            controller.start()
        }
        if args.contains("--preview-window") { showPreviewWindow() }
    }

    /// Development aid for screenshots and UI checks: the same panel in an ordinary window, because a menu bar
    /// manager may hide the status item. Not reachable from the UI.
    private var previewWindow: NSWindow?
    private func showPreviewWindow() {
        if CommandLine.arguments.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        let root = PanelView()
            .background(.ultraThinMaterial)
            .environment(controller)
            .environment(presets)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 600),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.title = "Hush Preview"
        window.contentView = NSHostingView(rootView: root)
        window.center()
        window.makeKeyAndOrderFront(nil)
        previewWindow = window
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.disconnect()
    }
}

/// Menu bar glyph: reflects the current noise mode, dimmed while no headset is under control.
struct MenuBarIcon: View {
    let controller: HeadphoneController

    var body: some View {
        let mode = controller.isConnected ? controller.state.noise?.mode : nil
        Image(systemName: Self.symbol(for: mode, connected: controller.isConnected))
            .accessibilityLabel(controller.isConnected ? "Hush, \(mode?.title ?? "connected")" : "Hush, not connected")
    }

    static func symbol(for mode: NoiseMode?, connected: Bool) -> String {
        guard connected else { return "headphones" }
        return switch mode {
        case .noiseCancelling?, .windReduction?: "headphones.circle.fill"
        case .ambient?: "ear.fill"
        default: "headphones.circle"
        }
    }
}

/// Open at Login via SMAppService (works for ad-hoc signed apps; macOS may ask the user to approve once).
@MainActor
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
