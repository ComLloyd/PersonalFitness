import SwiftUI

/// Visual barbell plate calculator (lb or kg) — computes exact plates per side for any target working weight.
struct PlateCalculatorSheet: View {
    let metric: Bool
    @State var targetWeight: Double
    @Environment(\.dismiss) private var dismiss

    private var barWeight: Double { metric ? 20.0 : 45.0 }
    private var availablePlates: [Double] { metric ? [25, 20, 15, 10, 5, 2.5, 1.25] : [45, 35, 25, 10, 5, 2.5] }
    private var unit: String { metric ? "kg" : "lb" }

    private var platesPerSide: [Double] {
        var remaining = max(0, (targetWeight - barWeight) / 2.0)
        var plates: [Double] = []
        for plate in availablePlates {
            while remaining + 0.001 >= plate {
                plates.append(plate)
                remaining -= plate
            }
        }
        return plates
    }

    private var achievableTotal: Double {
        barWeight + platesPerSide.reduce(0, +) * 2
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    VStack(spacing: 6) {
                        Text("TARGET BARBELL LOAD")
                            .font(.caption2.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(Theme.mint)
                        Text("\(targetWeight.formatted(.number.precision(.fractionLength(0...1)))) \(unit)")
                            .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                        Text("Standard \(Int(barWeight)) \(unit) bar · \(platesPerSide.isEmpty ? "Empty bar" : "Loadable: \(achievableTotal.formatted(.number.precision(.fractionLength(0...1)))) \(unit)")")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.top, 10)

                    // Quick adjustment stepper
                    HStack(spacing: 12) {
                        ForEach(metric ? [-10.0, -2.5, 2.5, 10.0] : [-20.0, -5.0, 5.0, 20.0], id: \.self) { delta in
                            Button {
                                targetWeight = max(barWeight, targetWeight + delta)
                            } label: {
                                Text("\(delta > 0 ? "+" : "")\(delta.formatted(.number.precision(.fractionLength(0...1))))")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(delta > 0 ? Color.black : Theme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(delta > 0 ? Theme.mint : Color.white.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Visual barbell sleeve & plates
                    VStack(spacing: 12) {
                        Text("PLATES PER SIDE")
                            .font(.caption2.weight(.bold))
                            .tracking(1.0)
                            .foregroundStyle(Theme.textSecondary)

                        ZStack {
                            // Bar shaft
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.white.opacity(0.28))
                                .frame(height: 10)

                            HStack(spacing: 4) {
                                Spacer()
                                ForEach(Array(platesPerSide.enumerated()), id: \.offset) { _, plate in
                                    let h = plateHeight(plate)
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(plateColor(plate))
                                        .overlay(
                                            Text(plate.formatted(.number.precision(.fractionLength(0...1))))
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(Color.black)
                                                .rotationEffect(.degrees(-90))
                                                .fixedSize()
                                        )
                                        .frame(width: 24, height: h)
                                }
                                Spacer()
                            }
                        }
                        .frame(height: 112)
                        .padding(.horizontal, 12)
                        .glassCard(cornerRadius: 20)

                        if platesPerSide.isEmpty {
                            Text("Just the \(Int(barWeight)) \(unit) barbell — no plates needed.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        } else {
                            let summary = Dictionary(grouping: platesPerSide, by: { $0 })
                                .sorted { $0.key > $1.key }
                                .map { "\($0.value.count) × \($0.key.formatted(.number.precision(.fractionLength(0...1)))) \(unit)" }
                                .joined(separator: "  ·  ")
                            Text("Each side: \(summary)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                        }
                    }

                    // Common quick presets
                    VStack(alignment: .leading, spacing: 8) {
                        Text("QUICK PRESETS")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.textSecondary)
                        let presets: [Double] = metric ? [40, 60, 80, 100, 120, 140] : [95, 135, 185, 225, 275, 315]
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(presets, id: \.self) { w in
                                Button { targetWeight = w } label: {
                                    Text("\(Int(w)) \(unit)")
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(abs(targetWeight - w) < 0.1 ? Color.black : Theme.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(abs(targetWeight - w) < 0.1 ? Theme.mint : Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .darkScreenBackground()
            .navigationTitle("Plate Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func plateHeight(_ plate: Double) -> CGFloat {
        let ratio = metric ? (plate / 25.0) : (plate / 45.0)
        return max(42, min(96, 40 + CGFloat(ratio) * 56))
    }

    private func plateColor(_ plate: Double) -> Color {
        if metric {
            if plate >= 25 { return Color(red: 0.90, green: 0.34, blue: 0.34) }
            if plate >= 20 { return Theme.mint }
            if plate >= 15 { return Color(red: 0.94, green: 0.78, blue: 0.30) }
            if plate >= 10 { return Color(red: 0.45, green: 0.85, blue: 0.65) }
            return Color.white.opacity(0.78)
        } else {
            if plate >= 45 { return Theme.mint }
            if plate >= 35 { return Color(red: 0.94, green: 0.78, blue: 0.30) }
            if plate >= 25 { return Color(red: 0.45, green: 0.85, blue: 0.65) }
            return Color.white.opacity(0.78)
        }
    }
}
