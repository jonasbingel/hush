import AppKit
import SwiftUI

/// The menu bar panel: one fixed-width column that swaps between the controls and the settings page.
struct PanelView: View {
    @Environment(HeadphoneController.self) private var controller
    @State private var showingSettings = CommandLine.arguments.contains("--settings") // --settings: dev preview aid

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if showingSettings {
                    SettingsPage { withAnimation(.snappy) { showingSettings = false } }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else {
                    MainPage { withAnimation(.snappy) { showingSettings = true } }
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .padding(16)

            if let toast = controller.toast {
                ToastView(toast: toast)
            }
        }
        .frame(width: 320)
        .animation(.snappy, value: controller.toast)
        .animation(.snappy, value: controller.isConnected)
    }
}

struct MainPage: View {
    @Environment(HeadphoneController.self) private var controller
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HeaderView()
            if controller.isConnected {
                if let alert = controller.state.alert { AlertBanner(alert: alert) }
                NoiseSection()
                VolumeRow()
                Divider().opacity(0.5)
                SoundSection()
                Divider().opacity(0.5)
                PresetsSection()
            } else {
                ConnectionStatusView()
            }
            Divider().opacity(0.5)
            HStack {
                FooterButton(title: "Settings", symbol: "gearshape", action: openSettings)
                Spacer()
                FooterButton(title: "Quit", symbol: "power") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
    }
}

// MARK: - Header

struct HeaderView: View {
    @Environment(HeadphoneController.self) private var controller

    var body: some View {
        let state = controller.state
        HStack(spacing: 12) {
            Image(systemName: "headphones")
                .font(.system(size: 21, weight: .medium))
                .frame(width: 46, height: 46)
                .glassEffect(.regular, in: .circle)
                .opacity(controller.isConnected ? 1 : 0.55)

            VStack(alignment: .leading, spacing: 4) {
                Text(controller.isConnected ? (state.modelName ?? controller.selectedName) : controller.selectedName)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 7) {
                    if controller.isConnected {
                        if let level = state.battery.headlineLevel {
                            BatteryLabel(level: level, charging: state.battery.isCharging)
                        }
                        if let codec = state.codec, codec != .unsettled { Badge(text: codec.title) }
                    } else {
                        Text(controller.phase.shortStatus)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
            DeviceMenu()
        }
    }
}

/// Switch between paired Sony headsets and connect / disconnect the control channel.
struct DeviceMenu: View {
    @Environment(HeadphoneController.self) private var controller

    var body: some View {
        Menu {
            ForEach(controller.knownHeadphones) { known in
                Button {
                    controller.connect(address: known.address, initiate: true)
                } label: {
                    if known.address == controller.selectedAddress && controller.isConnected {
                        Label(known.name, systemImage: "checkmark")
                    } else {
                        Text(known.isConnected ? known.name : "\(known.name) (not connected)")
                    }
                }
            }
            if !controller.knownHeadphones.isEmpty { Divider() }
            if controller.isConnected || controller.isConnecting {
                Button("Disconnect Controls") { controller.disconnect() }
            }
            Button("Refresh") {
                controller.rescan()
                controller.refreshStatus()
            }
            Button("Bluetooth Settings…") { SystemLinks.open(.bluetooth) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 26, height: 26)
                .contentShape(.circle)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Headphones")
    }
}

// MARK: - Noise control

struct NoiseSection: View {
    @Environment(HeadphoneController.self) private var controller
    @Namespace private var glass
    @State private var draftLevel: Double?

    var body: some View {
        if let cap = controller.state.capabilities.noise, let base = controller.noiseBase {
            VStack(spacing: 12) {
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 0) {
                        ForEach(cap.modes) { mode in
                            ModeButton(mode: mode, selected: base.mode == mode, namespace: glass) {
                                guard base.mode != mode else { return }
                                controller.requestNoise { $0.mode = mode }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }

                if base.mode == .ambient {
                    ambientControls(cap: cap, base: base)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.snappy, value: base.mode)
            .onChange(of: base.mode) {
                // The slider can vanish mid-drag (mode changed on the headset): drop the draft and pending frames.
                if draftLevel != nil {
                    draftLevel = nil
                    controller.endNoiseDrag()
                }
            }
        }
    }

    @ViewBuilder
    private func ambientControls(cap: NoiseControlCapability, base: NoiseControl) -> some View {
        let level = draftLevel ?? Double(base.ambientLevel)
        HStack(spacing: 10) {
            Image(systemName: "ear")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Slider(value: Binding(get: { level }, set: { newValue in
                let rounded = newValue.rounded()
                guard rounded != draftLevel else { return }
                draftLevel = rounded
                controller.dragAmbientLevel(Int(rounded))
            }), in: Double(cap.ambientRange.lowerBound)...Double(cap.ambientRange.upperBound)) { editing in
                guard !editing, let final = draftLevel else { return }
                controller.endNoiseDrag()
                controller.requestNoise { $0.ambientLevel = Int(final) }
                draftLevel = nil
            }
            .controlSize(.small)
            .accessibilityLabel("Ambient sound level")
            Text("\(Int(level))")
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 20, alignment: .trailing)
            if cap.supportsVoiceFocus {
                Button {
                    controller.requestNoise { $0.focusOnVoice.toggle() }
                } label: {
                    Image(systemName: "person.wave.2")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 30, height: 22)
                }
                .buttonStyle(.plain)
                .foregroundStyle(base.focusOnVoice ? Color.white : Color.primary)
                .selectableGlass(base.focusOnVoice, in: Capsule())
                .help(base.focusOnVoice ? "Focus on Voice is on" : "Focus on Voice is off")
                .accessibilityLabel("Focus on Voice")
                .accessibilityValue(base.focusOnVoice ? "On" : "Off")
            }
        }
    }
}

struct ModeButton: View {
    let mode: NoiseMode
    let selected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .frame(width: 46, height: 46)
                    .selectableGlass(selected, in: Circle())
                    .glassEffectID(mode.id, in: namespace)
                Text(mode == .noiseCancelling ? "Noise\nCanceling" : mode.shortTitle)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .fixedSize(horizontal: true, vertical: true)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Volume

struct VolumeRow: View {
    @Environment(HeadphoneController.self) private var controller
    @State private var draft: Double?

    static let range = 0.0...30.0

    var body: some View {
        if controller.state.capabilities.playback, let volume = controller.state.nowPlaying.volume {
            let value = draft ?? Double(volume)
            HStack(spacing: 10) {
                Image(systemName: value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                    .contentTransition(.symbolEffect(.replace))
                Slider(value: Binding(get: { value }, set: { draft = $0.rounded() }), in: Self.range) { editing in
                    guard !editing, let final = draft else { return }
                    Task {
                        await controller.perform(.volume(Int(final)))
                        draft = nil
                    }
                }
                .controlSize(.small)
                .accessibilityLabel("Headphone volume")
                Text("\(Int(value))")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 20, alignment: .trailing)
            }
        }
    }
}

// MARK: - Sound

struct SoundSection: View {
    @Environment(HeadphoneController.self) private var controller
    @AppStorage("showEqualizerCurve") private var showCurve = false

    var body: some View {
        let state = controller.state
        let caps = state.capabilities
        VStack(spacing: 10) {
            if let eqCap = caps.equalizer, let eq = state.equalizer {
                SettingRow(symbol: "slider.vertical.3", title: "Equalizer",
                           detail: state.equalizerAvailable == false ? "Unavailable in this listening mode" : nil) {
                    HStack(spacing: 6) {
                        EqualizerPresetMenu(cap: eqCap, current: eq.presetID)
                        Button {
                            withAnimation(.snappy) { showCurve.toggle() }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .rotationEffect(.degrees(showCurve ? 180 : 0))
                                .frame(width: 22, height: 22)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help(showCurve ? "Hide curve" : "Edit curve")
                        .accessibilityLabel(showCurve ? "Hide equalizer curve" : "Show equalizer curve")
                    }
                }
                .disabled(state.equalizerAvailable == false)
                if showCurve {
                    EqualizerEditor(cap: eqCap, eq: eq)
                        .disabled(state.equalizerAvailable == false)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            if let listening = caps.listeningMode {
                SettingRow(symbol: "music.note.house", title: "Listening Mode") {
                    ListeningModeMenu(cap: listening, current: state.listeningMode)
                }
            }
            if let name = caps.upscalingName {
                ToggleRow(symbol: "sparkles", title: name, value: state.upscaling?.enabled) { controller.apply(.upscaling($0)) }
            }
            if caps.speakToChat {
                ToggleRow(symbol: "bubble.left.and.text.bubble.right", title: "Speak-to-Chat",
                          value: state.speakToChat?.enabled) { controller.apply(.speakToChat($0)) }
            }
        }
    }
}

struct EqualizerPresetMenu: View {
    @Environment(HeadphoneController.self) private var controller
    let cap: EqualizerCapability
    let current: UInt8

    var body: some View {
        Menu {
            ForEach(cap.presets) { preset in
                Button {
                    controller.apply(.equalizerPreset(preset.id))
                } label: {
                    if preset.id == current { Label(preset.name, systemImage: "checkmark") } else { Text(preset.name) }
                }
            }
        } label: {
            Text(cap.presets.first { $0.id == current }?.name ?? EqualizerPreset.displayName(for: current))
                .font(.system(size: 12, weight: .medium))
        }
        .menuStyle(.button)
        .buttonStyle(.glass)
        .controlSize(.small)
        .fixedSize()
    }
}

struct ListeningModeMenu: View {
    @Environment(HeadphoneController.self) private var controller
    let cap: ListeningModeCapability
    let current: ListeningMode?

    var body: some View {
        Menu {
            option(.standard)
            if cap.backgroundMusic {
                Menu("Background Music") {
                    ForEach(RoomSize.allCases) { room in option(.backgroundMusic(room), title: room.title) }
                }
            }
            if cap.cinema { option(.cinema) }
        } label: {
            Text(current.map(Self.shortTitle) ?? "—").font(.system(size: 12, weight: .medium))
        }
        .menuStyle(.button)
        .buttonStyle(.glass)
        .controlSize(.small)
        .fixedSize()
    }

    private func option(_ mode: ListeningMode, title: String? = nil) -> some View {
        Button {
            controller.apply(.listeningMode(mode))
        } label: {
            let text = title ?? mode.title
            if mode == current { Label(text, systemImage: "checkmark") } else { Text(text) }
        }
    }

    static func shortTitle(_ mode: ListeningMode) -> String {
        switch mode {
        case .standard: "Standard"
        case .backgroundMusic: "Background"
        case .cinema: "Cinema"
        }
    }
}

// MARK: - Headset prompts

struct AlertBanner: View {
    @Environment(HeadphoneController.self) private var controller
    let alert: DeviceAlert

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(alert.title).font(.system(size: 12.5, weight: .semibold))
            Text(alert.message).font(.system(size: 11.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                if alert.requiresAnswer {
                    Button("Cancel") { controller.answerAlert(accept: false) }.buttonStyle(.glass)
                    Button("Continue") { controller.answerAlert(accept: true) }.buttonStyle(.glassProminent)
                } else {
                    Button("OK") { controller.answerAlert(accept: true) }.buttonStyle(.glass)
                }
            }
            .controlSize(.small)
        }
        .padding(12)
        .glassEffect(.regular.tint(.orange.opacity(0.18)), in: .rect(cornerRadius: 14))
    }
}

// MARK: - Not connected

struct ConnectionStatusView: View {
    @Environment(HeadphoneController.self) private var controller

    var body: some View {
        VStack(spacing: 10) {
            if controller.phase.isBusy {
                ProgressView().controlSize(.small)
            }
            Text(controller.phase.headline)
                .font(.system(size: 13, weight: .medium))
                .multilineTextAlignment(.center)
            if let detail = controller.phase.detail {
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            action
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    @ViewBuilder
    private var action: some View {
        switch controller.phase {
        case .permissionNeeded, .permissionDenied:
            Button("Open Privacy Settings") { SystemLinks.open(.bluetoothPrivacy) }.buttonStyle(.glass)
        case .noHeadphones, .bluetoothOff:
            Button("Bluetooth Settings…") { SystemLinks.open(.bluetooth) }.buttonStyle(.glass)
        case .waiting, .failed:
            if let address = controller.selectedAddress {
                Button("Connect") { controller.connect(address: address, initiate: true) }.buttonStyle(.glassProminent)
            }
        default:
            EmptyView()
        }
    }
}

extension ConnectionPhase {
    var shortStatus: String {
        switch self {
        case .starting: "Starting…"
        case .permissionNeeded, .permissionDenied: "Needs Bluetooth access"
        case .bluetoothOff: "Bluetooth is off"
        case .noHeadphones: "No headphones paired"
        case .waiting: "Not connected"
        case .connecting, .initializing: "Connecting…"
        case .reconnecting: "Reconnecting…"
        case .failed: "Connection failed"
        case .connected: "Connected"
        }
    }

    var headline: String {
        switch self {
        case .starting: "Starting…"
        case .permissionNeeded: "Hush needs Bluetooth access"
        case .permissionDenied: "Bluetooth access is turned off for Hush"
        case .bluetoothOff: "Bluetooth is turned off"
        case .noHeadphones: "No Sony headphones paired"
        case .waiting(let name): "\(name) isn't connected"
        case .connecting(let name), .initializing(let name): "Connecting to \(name)…"
        case .reconnecting(let name, _): "Reconnecting to \(name)…"
        case .failed(let name, _): "Couldn't connect to \(name)"
        case .connected: "Connected"
        }
    }

    var detail: String? {
        switch self {
        case .permissionNeeded: "Allow Bluetooth when macOS asks."
        case .permissionDenied: "Turn it on in Privacy & Security › Bluetooth."
        case .noHeadphones: "Pair your WH-1000XM4 or XM6 in System Settings › Bluetooth first."
        case .waiting: "Turn your headphones on, or connect them to this Mac."
        case .failed(_, let message): message
        default: nil
        }
    }
}

enum SystemLinks {
    enum Target { case bluetooth, bluetoothPrivacy }

    static func open(_ target: Target) {
        let url = switch target {
        case .bluetooth: "x-apple.systempreferences:com.apple.BluetoothSettings"
        case .bluetoothPrivacy: "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth"
        }
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }
}
