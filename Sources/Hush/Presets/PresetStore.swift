import Foundation
import Observation

/// One of the three user presets. `nil` fields are "leave unchanged", so a preset can be as small as a single
/// noise mode (the seeded defaults) or a full snapshot (after "Save Current Settings").
struct Preset: Codable, Identifiable, Equatable, Sendable {
    struct Noise: Codable, Equatable, Sendable {
        var mode: NoiseMode
        var ambientLevel: Int
        var focusOnVoice: Bool
    }

    struct Equalizer: Codable, Equatable, Sendable {
        var presetID: UInt8
        /// Only stored for editable presets (Manual / Custom n); fixed presets carry their own curve.
        var bands: [Int]?
        var clearBass: Int?
    }

    var id: Int
    var name: String
    var symbol: String
    var noise: Noise?
    var equalizer: Equalizer?
    var upscaling: Bool?
    var speakToChat: Bool?
    var listeningMode: ListeningMode?

    var isEmpty: Bool {
        noise == nil && equalizer == nil && upscaling == nil && speakToChat == nil && listeningMode == nil
    }

    static let symbols = ["moon.stars.fill", "figure.walk", "bubble.left.and.bubble.right.fill", "airplane",
                          "tram.fill", "book.fill", "laptopcomputer", "music.note", "gamecontroller.fill", "leaf.fill"]

    static let defaults: [Preset] = [
        Preset(id: 0, name: "Deep Focus", symbol: "moon.stars.fill",
               noise: Noise(mode: .noiseCancelling, ambientLevel: 10, focusOnVoice: false)),
        Preset(id: 1, name: "Out & About", symbol: "figure.walk",
               noise: Noise(mode: .ambient, ambientLevel: 12, focusOnVoice: false)),
        Preset(id: 2, name: "Conversation", symbol: "bubble.left.and.bubble.right.fill",
               noise: Noise(mode: .ambient, ambientLevel: 20, focusOnVoice: true)),
    ]

    /// Everything the headset currently reports that a preset can hold.
    @MainActor
    static func capture(from state: DeviceState, id: Int, name: String, symbol: String) -> Preset {
        var preset = Preset(id: id, name: name, symbol: symbol)
        if let noise = state.noise {
            preset.noise = Noise(mode: noise.mode, ambientLevel: noise.ambientLevel, focusOnVoice: noise.focusOnVoice)
        }
        // An EQ the headset can't use right now (V2 Background Music) is not saved: it would fail on apply.
        if let eq = state.equalizer, state.equalizerAvailable != false {
            let editable = EqualizerPreset(id: eq.presetID, name: "").isEditable
            preset.equalizer = Equalizer(presetID: eq.presetID, bands: editable ? eq.bands : nil,
                                         clearBass: editable ? eq.clearBass : nil)
        }
        preset.upscaling = state.upscaling?.enabled
        preset.speakToChat = state.speakToChat?.enabled
        preset.listeningMode = state.listeningMode
        return preset
    }

    /// The writes needed to reach this preset from `state`, in a safe order, limited to what the headset supports.
    /// Values that already match are skipped, so applying an active preset sends nothing.
    @MainActor
    func changes(for state: DeviceState) -> [DeviceChange] {
        let caps = state.capabilities
        var changes: [DeviceChange] = []

        // Listening mode first: Background Music disables the equalizer on V2.
        if let listeningMode, let cap = caps.listeningMode {
            let supported: Bool = switch listeningMode {
            case .standard: true
            case .backgroundMusic: cap.backgroundMusic
            case .cinema: cap.cinema
            }
            if supported { changes.append(.listeningMode(listeningMode)) }
        }
        if let noise, let cap = caps.noise, let current = state.noise, cap.modes.contains(noise.mode) {
            var value = current
            value.mode = noise.mode
            value.focusOnVoice = cap.supportsVoiceFocus ? noise.focusOnVoice : current.focusOnVoice
            value.ambientLevel = min(max(noise.ambientLevel, cap.ambientRange.lowerBound), cap.ambientRange.upperBound)
            changes.append(.noise(value, dragging: false))
        }
        if let equalizer, let cap = caps.equalizer, cap.presets.contains(where: { $0.id == equalizer.presetID }) {
            changes.append(.equalizerPreset(equalizer.presetID))
            if let bands = equalizer.bands, bands.count == cap.bandCount {
                let clamped = bands.map { min(max($0, cap.bandRange.lowerBound), cap.bandRange.upperBound) }
                changes.append(.equalizerBands(bands: clamped, clearBass: cap.hasClearBass ? equalizer.clearBass : nil))
            }
        }
        if let upscaling, caps.upscalingName != nil { changes.append(.upscaling(upscaling)) }
        if let speakToChat, caps.speakToChat { changes.append(.speakToChat(speakToChat)) }

        // Bands target the preset that is active *after* the switch, so they are never skipped when switching.
        let switchesPreset = equalizer.map { state.equalizer?.presetID != $0.presetID } ?? false
        return changes.filter { change in
            if case .equalizerBands = change, switchesPreset { return true }
            return change.isReflected(in: state) != true
        }
    }

    /// True when the headset already matches every field this preset sets (and it sets at least one).
    @MainActor
    func isActive(in state: DeviceState) -> Bool {
        guard !isEmpty, state.capabilitiesKnown else { return false }
        if let noise {
            guard let current = state.noise, current.mode == noise.mode else { return false }
            if noise.mode == .ambient {
                guard current.ambientLevel == noise.ambientLevel else { return false }
                if state.capabilities.noise?.supportsVoiceFocus == true, current.focusOnVoice != noise.focusOnVoice { return false }
            }
        }
        if let equalizer {
            guard let current = state.equalizer, current.presetID == equalizer.presetID else { return false }
            if let bands = equalizer.bands, bands != current.bands { return false }
        }
        if let upscaling, state.upscaling?.enabled != upscaling { return false }
        if let speakToChat, state.speakToChat?.enabled != speakToChat { return false }
        if let listeningMode, state.capabilities.listeningMode != nil, state.listeningMode != listeningMode { return false }
        return true
    }
}

/// Three preset slots persisted as JSON in Application Support.
@MainActor
@Observable
final class PresetStore {
    static let slotCount = 3

    private(set) var presets: [Preset]
    private(set) var applyingID: Int?
    private let fileURL: URL

    init(fileURL: URL = PresetStore.defaultURL) {
        self.fileURL = fileURL
        let loaded = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode([Preset].self, from: $0) }
        presets = Self.normalized(loaded ?? Preset.defaults)
    }

    nonisolated static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hush", isDirectory: true)
            .appendingPathComponent("presets.json")
    }

    /// Exactly `slotCount` presets with ids 0…n-1, whatever the file contained.
    static func normalized(_ list: [Preset]) -> [Preset] {
        (0..<slotCount).map { slot in
            var preset = list.first { $0.id == slot } ?? Preset.defaults[slot]
            preset.id = slot
            if preset.name.trimmingCharacters(in: .whitespaces).isEmpty { preset.name = Preset.defaults[slot].name }
            return preset
        }
    }

    func saveCurrent(into slot: Int, from state: DeviceState) {
        guard presets.indices.contains(slot) else { return }
        let old = presets[slot]
        presets[slot] = Preset.capture(from: state, id: slot, name: old.name, symbol: old.symbol)
        persist()
    }

    func rename(_ slot: Int, to name: String, symbol: String? = nil) {
        guard presets.indices.contains(slot) else { return }
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        if !trimmed.isEmpty { presets[slot].name = trimmed }
        if let symbol { presets[slot].symbol = symbol }
        persist()
    }

    func reset(_ slot: Int) {
        guard presets.indices.contains(slot) else { return }
        presets[slot] = Preset.defaults[slot]
        persist()
    }

    /// Applies a preset as one verified transaction. Returns false if the headset did not keep a change.
    @discardableResult
    func apply(_ slot: Int, using controller: HeadphoneController) async -> Bool {
        guard presets.indices.contains(slot), applyingID == nil else { return false }
        let preset = presets[slot]
        let changes = preset.changes(for: controller.state)
        guard !changes.isEmpty else { return true }
        applyingID = slot
        defer { applyingID = nil }
        let result = await controller.performGroup(changes)
        return result.failed == nil
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(presets).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Hush: could not save presets: \(error.localizedDescription)")
        }
    }
}
