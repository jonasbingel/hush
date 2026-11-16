import SwiftUI

/// Everything that is set once and rarely touched. Rows appear only for features the headset reports.
struct SettingsPage: View {
    @Environment(HeadphoneController.self) private var controller
    let back: () -> Void

    @State private var openAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        let state = controller.state
        let caps = state.capabilities
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Back")
                Text("Settings").font(.system(size: 15, weight: .semibold))
                Spacer()
            }

            if controller.isConnected {
                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel(state.modelName ?? "Headphones")
                    if caps.autoPause {
                        ToggleRow(symbol: "pause.circle", title: "Pause When Taken Off", value: state.autoPause) {
                            controller.apply(.autoPause($0))
                        }
                    }
                    if !caps.autoPowerOffOptions.isEmpty {
                        SettingRow(symbol: "powersleep", title: "Auto Power Off") {
                            Picker("Automatic Power Off", selection: Binding(
                                get: { state.autoPowerOff ?? caps.autoPowerOffOptions[0].id },
                                set: { controller.apply(.autoPowerOff($0)) })) {
                                ForEach(caps.autoPowerOffOptions) { Text($0.title).tag($0.id) }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .fixedSize()
                        }
                    }
                    if caps.speakToChatOptions, let stc = state.speakToChat {
                        SettingRow(symbol: "waveform", title: "Chat Sensitivity") {
                            Picker("Sensitivity", selection: Binding(
                                get: { stc.sensitivity ?? .auto },
                                set: { controller.apply(.speakToChatOptions($0, stc.timeout ?? .standard)) })) {
                                ForEach(ChatSensitivity.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden().controlSize(.small).fixedSize()
                        }
                        SettingRow(symbol: "timer", title: "End Chat After") {
                            Picker("End after", selection: Binding(
                                get: { stc.timeout ?? .standard },
                                set: { controller.apply(.speakToChatOptions(stc.sensitivity ?? .auto, $0)) })) {
                                ForEach(ChatTimeout.allCases) { Text(Self.timeoutTitle($0, seconds: caps.speakToChatTimeoutSeconds)).tag($0) }
                            }
                            .labelsHidden().controlSize(.small).fixedSize()
                        }
                    }
                    if caps.connectionPriority, let priority = state.connectionPriority {
                        SettingRow(symbol: "antenna.radiowaves.left.and.right", title: "Bluetooth Connection",
                                   detail: "Changing this reconnects the headphones.") {
                            Picker("Connection", selection: Binding(get: { priority }, set: { controller.apply(.connectionPriority($0)) })) {
                                Text("Sound Quality").tag(ConnectionPriority.soundQuality)
                                Text("Stability").tag(ConnectionPriority.stableConnection)
                            }
                            .labelsHidden().controlSize(.small).fixedSize()
                        }
                    }
                    ForEach(state.generalSettings.filter(\.isBoolean)) { setting in
                        ToggleRow(symbol: setting.symbol, title: Self.shortTitle(setting), detail: setting.detail, value: setting.value) {
                            controller.apply(.generalSetting(slot: setting.slot, value: $0))
                        }
                    }
                    if caps.voiceGuidance {
                        ToggleRow(symbol: "speaker.wave.1", title: "Voice Guidance", value: state.voiceGuidance) {
                            controller.apply(.voiceGuidance($0))
                        }
                    }
                    if caps.ncOptimizer {
                        SettingRow(symbol: "dial.medium", title: "NC Optimizer",
                                   detail: "Wear the headphones; you'll hear test tones.") {
                            if state.optimizer == .running {
                                Button("Cancel") { controller.cancelNoiseOptimizer() }.buttonStyle(.glass).controlSize(.small)
                            } else {
                                Button("Start") { controller.startNoiseOptimizer() }.buttonStyle(.glass).controlSize(.small)
                            }
                        }
                    }
                    if caps.powerOff {
                        SettingRow(symbol: "power", title: "Power") {
                            Button("Turn Off") { controller.powerOff() }.buttonStyle(.glass).controlSize(.small)
                        }
                    }
                }
                Divider().opacity(0.5)
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionLabel("Hush")
                SettingRow(symbol: "arrow.right.circle", title: "Open at Login", detail: loginError) {
                    Toggle("Open at Login", isOn: Binding(get: { openAtLogin }, set: { on in
                        do {
                            try LoginItem.set(on)
                            loginError = nil
                            if on, LoginItem.needsApproval {
                                loginError = "Allow Hush in System Settings › Login Items."
                                LoginItem.openSettings()
                            }
                        } catch {
                            loginError = error.localizedDescription
                        }
                        openAtLogin = LoginItem.isEnabled
                    }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                }
            }

            if controller.isConnected {
                Text(deviceInfo(state))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Hush \(Self.version) · Protocol layer from Open Sound Connect (MIT). Not affiliated with Sony.")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func deviceInfo(_ state: DeviceState) -> String {
        [state.modelName, state.firmware.map { "Firmware \($0)" }, state.colorName, state.family.map { "Protocol \($0.rawValue)" }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    /// Settings-page labels short enough for the 320 pt panel.
    static func shortTitle(_ setting: GeneralSetting) -> String {
        switch setting.key {
        case "TOUCH_PANEL_SETTING": "Touch Controls"
        case "MULTIPOINT_SETTING": "Connect 2 Devices"
        case "SIDETONE_SETTING": "Hear Voice on Calls"
        default: setting.title
        }
    }

    static func timeoutTitle(_ timeout: ChatTimeout, seconds: [UInt8]) -> String {
        if timeout == .never { return "Never" }
        guard Int(timeout.rawValue) < seconds.count, seconds[Int(timeout.rawValue)] > 0 else { return timeout.title }
        let value = Int(seconds[Int(timeout.rawValue)])
        return value % 60 == 0 ? "\(value / 60) min" : "\(value) s"
    }

    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
}
