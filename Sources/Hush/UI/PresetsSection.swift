import SwiftUI

/// Three preset tiles. Click applies; right-click (or the ••• menu while hovering) saves, renames, re-icons, resets.
struct PresetsSection: View {
    @Environment(HeadphoneController.self) private var controller
    @Environment(PresetStore.self) private var store
    @State private var renaming: Int?
    @State private var nameDraft = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel("Presets")
                Text("Right-click to save")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize()
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(store.presets) { preset in
                        tile(preset)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tile(_ preset: Preset) -> some View {
        let active = preset.isActive(in: controller.state)
        let applying = store.applyingID == preset.id
        Button {
            if renaming != nil {
                // Clicking any tile ends a rename (saving it); clicking the tile being renamed does nothing else.
                let wasThis = renaming == preset.id
                finishRename()
                if wasThis { return }
            }
            Task { await store.apply(preset.id, using: controller) }
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Image(systemName: preset.symbol)
                        .font(.system(size: 15, weight: .medium))
                        .opacity(applying ? 0 : 1)
                    if applying { ProgressView().controlSize(.small) }
                }
                .frame(height: 20)
                if renaming == preset.id {
                    TextField("Name", text: $nameDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .multilineTextAlignment(.center)
                        .focused($nameFocused)
                        .onSubmit { finishRename() }
                        .onExitCommand { renaming = nil }
                        .onChange(of: nameFocused) { _, focused in if !focused { finishRename() } }
                } else {
                    Text(preset.name)
                        .font(.system(size: 11, weight: active ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .foregroundStyle(active ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .selectableGlass(active, in: RoundedRectangle(cornerRadius: 14))
        .disabled(store.applyingID != nil && !applying)
        .help(summary(of: preset))
        .accessibilityLabel("Preset \(preset.name)")
        .accessibilityValue(active ? "Active" : "")
        .accessibilityHint("Applies the preset. Use the context menu to save current settings into it.")
        .contextMenu {
            Button("Save Current Settings Here") { store.saveCurrent(into: preset.id, from: controller.state) }
                .disabled(!controller.isConnected)
            Button("Rename…") { startRename(preset) }
            Menu("Icon") {
                ForEach(Preset.symbols, id: \.self) { symbol in
                    Button { store.rename(preset.id, to: preset.name, symbol: symbol) } label: { Image(systemName: symbol) }
                }
            }
            Divider()
            Button("Reset to Default") { store.reset(preset.id) }
        }
    }

    private func startRename(_ preset: Preset) {
        nameDraft = preset.name
        renaming = preset.id
        DispatchQueue.main.async { nameFocused = true }
    }

    private func finishRename() {
        if let slot = renaming { store.rename(slot, to: nameDraft) }
        renaming = nil
    }

    /// Tooltip listing what the preset changes.
    private func summary(of preset: Preset) -> String {
        var parts: [String] = []
        if let noise = preset.noise {
            var text = noise.mode.title
            if noise.mode == .ambient { text += " \(noise.ambientLevel)\(noise.focusOnVoice ? ", voice focus" : "")" }
            parts.append(text)
        }
        if let eq = preset.equalizer { parts.append("EQ \(EqualizerPreset.displayName(for: eq.presetID))") }
        if let mode = preset.listeningMode { parts.append(mode.title) }
        if let on = preset.upscaling { parts.append("DSEE \(on ? "on" : "off")") }
        if let on = preset.speakToChat { parts.append("Speak-to-Chat \(on ? "on" : "off")") }
        return parts.isEmpty ? "Empty preset" : parts.joined(separator: " · ")
    }
}
