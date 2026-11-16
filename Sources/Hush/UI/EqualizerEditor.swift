import SwiftUI

/// Drag-to-shape EQ curve. Works for the XM6 (10 bands, ±6) and XM4 (5 bands ±10 plus Clear Bass).
/// Dragging a fixed preset switches the headset to Manual first, then writes the bands — as one transaction.
struct EqualizerEditor: View {
    @Environment(HeadphoneController.self) private var controller
    let cap: EqualizerCapability
    let eq: EqualizerState

    @State private var draft: [Int]?
    @State private var draftClearBass: Double?

    var body: some View {
        let values = draft ?? normalized(eq.bands)
        VStack(spacing: 8) {
            // The curve keeps its own drag state; the draft is set only on commit, so the curve's
            // "changed?" check compares against what the headset reported, not against itself.
            EqualizerCurve(values: values, range: cap.bandRange, labels: cap.bandLabels) { values in
                draft = values
                commit(bands: values, clearBass: eq.clearBass)
            }
            .frame(height: 112)

            if cap.hasClearBass {
                let clearBass = draftClearBass ?? Double(eq.clearBass ?? 0)
                HStack(spacing: 10) {
                    Text("Clear Bass").font(.system(size: 11.5)).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { clearBass }, set: { draftClearBass = $0.rounded() }), in: -10...10) { editing in
                        guard !editing, let final = draftClearBass else { return }
                        commit(bands: values, clearBass: Int(final))
                    }
                    .controlSize(.mini)
                    .accessibilityLabel("Clear Bass")
                    Text(signed(Int(clearBass)))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 24, alignment: .trailing)
                }
            }
        }
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
        .onChange(of: eq) {
            // The headset confirmed (or replaced) the curve: show its values again.
            draft = nil
            draftClearBass = nil
        }
    }

    private func normalized(_ bands: [Int]) -> [Int] {
        bands.count == cap.bandCount ? bands : Array(repeating: 0, count: cap.bandCount)
    }

    private func commit(bands: [Int], clearBass: Int?) {
        var changes: [DeviceChange] = []
        if !EqualizerPreset(id: eq.presetID, name: "").isEditable {
            guard let target = cap.presets.first(where: { $0.id == 0xA0 }) ?? cap.presets.first(where: \.isEditable) else { return }
            changes.append(.equalizerPreset(target.id))
        }
        changes.append(.equalizerBands(bands: bands, clearBass: cap.hasClearBass ? clearBass : nil))
        Task {
            let result = await controller.performGroup(changes)
            // On failure keep nothing optimistic: fall back to what the headset reports.
            if result.failed != nil {
                draft = nil
                draftClearBass = nil
            }
        }
    }

    private func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }
}

/// The band graph itself: a smooth curve through one knob per band. Drag anywhere in a column to set that band.
struct EqualizerCurve: View {
    let values: [Int]
    let range: ClosedRange<Int>
    let labels: [String]
    let onCommit: ([Int]) -> Void

    @State private var dragging: [Int]?
    @State private var activeBand: Int?

    /// Keeps the knobs inside the frame; shared by the value→y mapping and its inverse.
    private let inset: CGFloat = 7

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let shown = dragging ?? values
                let points = shown.indices.map { point(for: $0, value: shown[$0], in: geo.size) }
                ZStack {
                    // Zero line.
                    Path { path in
                        let y = yPosition(0, height: geo.size.height)
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                    .stroke(.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))

                    // Fill under the curve, then the curve.
                    curvePath(points, closingAt: yPosition(range.lowerBound, height: geo.size.height))
                        .fill(LinearGradient(colors: [Theme.accent.opacity(0.35), Theme.accent.opacity(0.02)],
                                             startPoint: .top, endPoint: .bottom))
                    curvePath(points, closingAt: nil)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    ForEach(points.indices, id: \.self) { index in
                        Circle()
                            .fill(.white)
                            .frame(width: activeBand == index ? 11 : 7, height: activeBand == index ? 11 : 7)
                            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                            .position(points[index])
                    }
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let band = bandIndex(at: gesture.startLocation.x, width: geo.size.width)
                            var next = dragging ?? values
                            next[band] = value(at: gesture.location.y, height: geo.size.height)
                            activeBand = band
                            if next != dragging { dragging = next }
                        }
                        .onEnded { _ in
                            if let final = dragging, final != values { onCommit(final) }
                            dragging = nil
                            activeBand = nil
                        }
                )
                .animation(.snappy(duration: 0.18), value: shown)
            }
            HStack(spacing: 0) {
                ForEach(labels.indices, id: \.self) { index in
                    Text(labels[index])
                        .font(.system(size: 8.5, weight: activeBand == index ? .bold : .regular))
                        .foregroundStyle(activeBand == index ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        // VoiceOver / keyboard: one adjustable slider per band, committing like a drag does.
        .accessibilityRepresentation {
            VStack {
                ForEach(values.indices, id: \.self) { index in
                    Slider(value: Binding(get: { Double(values[index]) }, set: { newValue in
                        var next = values
                        next[index] = Int(newValue.rounded())
                        if next != values { onCommit(next) }
                    }), in: Double(range.lowerBound)...Double(range.upperBound), step: 1) {
                        Text("Equalizer \(labels[index]) hertz")
                    }
                }
            }
        }
    }

    private func columnWidth(_ width: CGFloat) -> CGFloat { width / CGFloat(max(values.count, 1)) }

    private func point(for index: Int, value: Int, in size: CGSize) -> CGPoint {
        CGPoint(x: columnWidth(size.width) * (CGFloat(index) + 0.5), y: yPosition(value, height: size.height))
    }

    private func yPosition(_ value: Int, height: CGFloat) -> CGFloat {
        let span = CGFloat(range.upperBound - range.lowerBound)
        let fraction = CGFloat(value - range.lowerBound) / span
        return inset + (1 - fraction) * (height - 2 * inset)
    }

    private func bandIndex(at x: CGFloat, width: CGFloat) -> Int {
        min(max(Int(x / columnWidth(width)), 0), values.count - 1)
    }

    private func value(at y: CGFloat, height: CGFloat) -> Int {
        let fraction = 1 - (y - inset) / max(height - 2 * inset, 1)
        let raw = CGFloat(range.lowerBound) + fraction * CGFloat(range.upperBound - range.lowerBound)
        return min(max(Int(raw.rounded()), range.lowerBound), range.upperBound)
    }

    /// Catmull-Rom style smoothing through the knob centres.
    private func curvePath(_ points: [CGPoint], closingAt baseline: CGFloat?) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last else { return }
            if let baseline {
                path.move(to: CGPoint(x: first.x, y: baseline))
                path.addLine(to: first)
            } else {
                path.move(to: first)
            }
            for index in 0..<(points.count - 1) {
                let p0 = points[max(index - 1, 0)], p1 = points[index], p2 = points[index + 1]
                let p3 = points[min(index + 2, points.count - 1)]
                let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
                let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
                path.addCurve(to: p2, control1: c1, control2: c2)
            }
            if let baseline {
                path.addLine(to: CGPoint(x: last.x, y: baseline))
                path.closeSubpath()
            }
        }
    }
}
