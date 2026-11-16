import SwiftUI

enum Theme {
    /// Selected-state tint. Fixed (not the system accent) so glass stays colored even while the panel is inactive.
    static let accent = Color(red: 0x00 / 255, green: 0x49 / 255, blue: 0x7E / 255) // #00497E
}

extension View {
    /// Interactive Liquid Glass; when selected, an accent fill sits inside the glass so the state reads at a glance
    /// (a glass tint alone is too faint over the menu bar material).
    func selectableGlass<S: Shape>(_ selected: Bool, in shape: S) -> some View {
        background {
            if selected {
                shape.fill(Theme.accent.gradient).transition(.opacity)
            }
        }
        .glassEffect(.regular.interactive(), in: shape)
    }
}

/// Small uppercase caption above a group ("PRESETS").
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Icon + title (+ optional detail) on the left, any control on the right.
struct SettingRow<Trailing: View>: View {
    let symbol: String
    let title: String
    var detail: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                if let detail, !detail.isEmpty {
                    Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 24)
    }
}

/// A switch row bound to a headset value. `value` nil = not reported yet (shown disabled).
struct ToggleRow: View {
    let symbol: String
    let title: String
    var detail: String?
    let value: Bool?
    let set: (Bool) -> Void

    var body: some View {
        SettingRow(symbol: symbol, title: title, detail: detail) {
            Toggle(title, isOn: Binding(get: { value ?? false }, set: set))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(value == nil)
        }
    }
}

/// Battery glyph + percentage, with charging bolt.
struct BatteryLabel: View {
    let level: Int
    let charging: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: charging ? "battery.100percent.bolt" : symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(level <= 15 && !charging ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            Text("\(level)%").monospacedDigit()
        }
        .font(.system(size: 12, weight: .medium))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Battery \(level) percent\(charging ? ", charging" : "")")
    }

    private var symbol: String {
        switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}

/// Outlined capsule tag ("AAC").
struct Badge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .tracking(0.4)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(.secondary.opacity(0.6), lineWidth: 1))
            .foregroundStyle(.secondary)
    }
}

struct ToastView: View {
    let toast: Toast

    var body: some View {
        Label(toast.message, systemImage: icon)
            .font(.system(size: 11.5, weight: .medium))
            .lineLimit(3)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(.regular.tint(tint), in: .rect(cornerRadius: 12))
            .padding(10)
            .allowsHitTesting(false) // never swallow clicks on the footer or presets underneath
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var icon: String {
        switch toast.style {
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    private var tint: Color? {
        switch toast.style {
        case .info: nil
        case .warning: .orange.opacity(0.25)
        case .error: .red.opacity(0.3)
        }
    }
}

/// Footer/text-style button used for "Settings" and "Quit".
struct FooterButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
