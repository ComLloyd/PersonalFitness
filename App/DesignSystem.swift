import SwiftUI
import FitnessCore

enum Theme {
    static let bg = Color(red: 0.016, green: 0.022, blue: 0.020)
    static let surface = Color(red: 0.055, green: 0.076, blue: 0.070)
    static let surfaceElevated = Color(red: 0.078, green: 0.110, blue: 0.100)
    static let surfaceDeep = Color(red: 0.036, green: 0.048, blue: 0.045)
    static let mint = Color(red: 0.486, green: 0.957, blue: 0.808)
    static let mintMuted = Color(red: 0.27, green: 0.64, blue: 0.53)
    static let mintTint = Color(red: 0.486, green: 0.957, blue: 0.808).opacity(0.14)
    static let emberDeep = Color(red: 0.95, green: 0.28, blue: 0.05)
    static let emberMid = Color(red: 1.0, green: 0.56, blue: 0.12)
    static let emberBright = Color(red: 1.0, green: 0.84, blue: 0.40)
    static let danger = Color(red: 0.86, green: 0.34, blue: 0.32)
    static let border = Color.white.opacity(0.09)
    static let borderSubtle = Color.white.opacity(0.06)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.62)
    static let textTertiary = Color.white.opacity(0.38)
    static let tabBarClearance: CGFloat = 104

    static func readinessColor(_ score: Int?) -> Color {
        guard let score else { return Color.white.opacity(0.22) }
        if score < 55 { return Color(red: 0.96, green: 0.55, blue: 0.24) }
        if score < 75 { return Color(red: 0.85, green: 0.82, blue: 0.36) }
        return mint
    }

    static var cardGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.072, green: 0.108, blue: 0.098), Color(red: 0.040, green: 0.056, blue: 0.052)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var rimGradient: LinearGradient {
        LinearGradient(
            colors: [Color.white.opacity(0.16), Color.white.opacity(0.04), mint.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct GlassSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var highlighted: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.cardGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        highlighted
                            ? LinearGradient(colors: [Theme.mint.opacity(0.38), Color.white.opacity(0.08), Theme.mint.opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            : Theme.rimGradient,
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 22, highlighted: Bool = false) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius, highlighted: highlighted))
    }

    func darkScreenBackground() -> some View {
        self.background(Theme.bg.ignoresSafeArea())
    }

    func darkListStyle() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
    }
}

struct AtmosphericHeaderBackdrop: View {
    var height: CGFloat = 170
    var opacity: Double = 0.58
    var tintOpacity: Double = 0.0

    var body: some View {
        ZStack(alignment: .bottom) {
            if tintOpacity > 0 {
                RadialGradient(
                    colors: [Theme.mint.opacity(tintOpacity), Color.clear],
                    center: .top,
                    startRadius: 8,
                    endRadius: height * 1.15
                )
            }
            Image("MountainHeader")
                .resizable()
                .scaledToFill()
                .frame(height: height)
                .clipped()
                .opacity(opacity)
            LinearGradient(
                colors: [Color.clear, Theme.bg.opacity(0.68), Theme.bg],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: height * 0.72)
        }
        .frame(height: height)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct WorkoutIconTile: View {
    let symbol: String
    var size: CGFloat = 46

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(Color(red: 0.10, green: 0.145, blue: 0.132))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(Theme.mint)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct IntensityBars: View {
    let intensity: TrainingIntensity

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(1...4, id: \.self) { level in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(level <= intensity.bars ? Theme.mint : Color.white.opacity(0.20))
                    .frame(width: 3, height: CGFloat(5.0 + Double(level) * 2.5))
            }
        }
        .accessibilityHidden(true)
    }
}

struct ContinuousFireDivider: View {
    let progress: Double
    let intensity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(1.0, max(0.0, progress))
        let glowStrength = min(1.0, max(0.25, intensity))
        TimelineView(.animation(minimumInterval: 1 / 20.0, paused: reduceMotion || clamped <= 0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let shimmer = reduceMotion ? 0.0 : sin(t * 2.6) * 0.06 + cos(t * 4.1) * 0.03
            let glowRadius = clamped > 0 ? (4.0 + 4.0 * glowStrength + shimmer * 12) : 0
            GeometryReader { geo in
                let width = max(0, geo.size.width * clamped)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 4.5)
                    if width > 0 {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Theme.emberDeep,
                                        Theme.emberMid,
                                        Theme.emberBright.opacity(min(1, 0.85 + shimmer))
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, width), height: 4.5)
                            .shadow(color: Theme.emberMid.opacity(0.55 * glowStrength), radius: glowRadius, x: 0, y: 0)
                            .shadow(color: Theme.emberDeep.opacity(0.40 * glowStrength), radius: glowRadius * 1.6, x: 0, y: 1)
                    }
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seven-day consistency")
        .accessibilityValue("\(Int((clamped * 7).rounded())) of 7 consistent days")
    }
}

struct SegmentedGlassControl<Selection: Hashable & CaseIterable>: View where Selection.AllCases: RandomAccessCollection {
    @Binding var selection: Selection
    let title: (Selection) -> String
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Selection.allCases), id: \.self) { item in
                let selected = selection == item
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selection = item
                    }
                } label: {
                    Text(title(item))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Color.black : Theme.textPrimary.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.mint)
                                    .shadow(color: Theme.mint.opacity(0.28), radius: 8, y: 0)
                                    .matchedGeometryEffect(id: "segmentPill", in: pillNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(Color(red: 0.06, green: 0.09, blue: 0.082))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        )
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct LiquidGlassTabBar: View {
    @Binding var selection: JournalTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(JournalTab.allCases, id: \.self) { tab in
                let isSelected = selection == tab
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: isSelected ? tab.selectedIcon : tab.icon)
                            .font(.system(size: 19, weight: isSelected ? .semibold : .regular))
                            .frame(height: 22)
                        Text(tab.rawValue)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(isSelected ? Theme.mint : Color.white.opacity(0.76))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .overlay(alignment: .bottom) {
                        if isSelected {
                            Capsule()
                                .fill(Theme.mint)
                                .frame(width: 24, height: 2.5)
                                .shadow(color: Theme.mint.opacity(0.8), radius: 5)
                                .offset(y: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule()
                        .fill(Color(red: 0.04, green: 0.07, blue: 0.064).opacity(0.72))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.20), Color.white.opacity(0.05), Theme.mint.opacity(0.16)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(0.55), radius: 18, y: 8)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

enum WorkoutVisuals {
    static func icon(for day: TrainingPlanDay, in state: TrainingState) -> String {
        let movements = day.items.compactMap { state.exercise(id: $0.exerciseID)?.movement }
        if movements.allSatisfy({ $0 == .mobility }) { return "figure.cooldown" }
        if movements.contains(.run) { return "figure.run" }
        if movements.contains(.cycle) { return "bicycle" }
        if movements.contains(.walk) && !movements.contains(where: \.isStrength) { return "figure.walk" }
        return "dumbbell.fill"
    }

    static func imageName(for day: TrainingPlanDay, in state: TrainingState) -> String {
        let movements = day.items.compactMap { state.exercise(id: $0.exerciseID)?.movement }
        if movements.contains(where: \.isEndurance) && !movements.contains(where: \.isStrength) {
            return "WorkoutCardio"
        }
        if movements.allSatisfy({ $0 == .mobility }) {
            return "WorkoutCardio"
        }
        return "WorkoutStrength"
    }
}
