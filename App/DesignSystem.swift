import SwiftUI
import UIKit
import FitnessCore

enum Theme {
    static func adaptive(dark: UIColor, light: UIColor) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    // Core Backgrounds — Warm Obsidian/Espresso (Dark) & Warm Alabaster Parchment (Light)
    static let bg = adaptive(
        dark: UIColor(red: 0.051, green: 0.039, blue: 0.035, alpha: 1),
        light: UIColor(red: 0.980, green: 0.953, blue: 0.933, alpha: 1)
    )
    static let surface = adaptive(
        dark: UIColor(red: 0.102, green: 0.078, blue: 0.071, alpha: 1),
        light: UIColor(red: 0.953, green: 0.910, blue: 0.882, alpha: 1)
    )
    static let surfaceElevated = adaptive(
        dark: UIColor(red: 0.145, green: 0.110, blue: 0.098, alpha: 1),
        light: UIColor(red: 0.976, green: 0.941, blue: 0.918, alpha: 1)
    )
    static let surfaceDeep = adaptive(
        dark: UIColor(red: 0.075, green: 0.055, blue: 0.051, alpha: 1),
        light: UIColor(red: 0.929, green: 0.875, blue: 0.843, alpha: 1)
    )

    // Primary Accent (`mint` kept as semantic token name for whole-app compatibility — now Copper-Rose / Terracotta)
    static let mint = adaptive(
        dark: UIColor(red: 0.898, green: 0.624, blue: 0.522, alpha: 1),
        light: UIColor(red: 0.682, green: 0.357, blue: 0.294, alpha: 1)
    )
    static let mintMuted = adaptive(
        dark: UIColor(red: 0.690, green: 0.435, blue: 0.361, alpha: 1),
        light: UIColor(red: 0.561, green: 0.275, blue: 0.224, alpha: 1)
    )
    static let mintTint = adaptive(
        dark: UIColor(red: 0.898, green: 0.624, blue: 0.522, alpha: 0.16),
        light: UIColor(red: 0.682, green: 0.357, blue: 0.294, alpha: 0.14)
    )
    static let onAccent = adaptive(
        dark: UIColor(red: 0.098, green: 0.063, blue: 0.055, alpha: 1),
        light: UIColor(red: 0.996, green: 0.976, blue: 0.961, alpha: 1)
    )

    static let emberDeep = Color(red: 0.78, green: 0.31, blue: 0.22)
    static let emberMid = Color(red: 0.90, green: 0.52, blue: 0.36)
    static let emberBright = Color(red: 0.96, green: 0.74, blue: 0.56)
    static let danger = adaptive(
        dark: UIColor(red: 0.88, green: 0.38, blue: 0.34, alpha: 1),
        light: UIColor(red: 0.76, green: 0.22, blue: 0.20, alpha: 1)
    )

    // Borders & Text — High contrast in both Dark & Light
    static let border = adaptive(
        dark: UIColor(red: 0.97, green: 0.92, blue: 0.89, alpha: 0.11),
        light: UIColor(red: 0.43, green: 0.28, blue: 0.23, alpha: 0.15)
    )
    static let borderSubtle = adaptive(
        dark: UIColor(red: 0.97, green: 0.92, blue: 0.89, alpha: 0.07),
        light: UIColor(red: 0.43, green: 0.28, blue: 0.23, alpha: 0.09)
    )
    static let textPrimary = adaptive(
        dark: UIColor(red: 0.969, green: 0.937, blue: 0.918, alpha: 1),
        light: UIColor(red: 0.137, green: 0.098, blue: 0.086, alpha: 1)
    )
    static let textSecondary = adaptive(
        dark: UIColor(red: 0.741, green: 0.663, blue: 0.627, alpha: 1),
        light: UIColor(red: 0.420, green: 0.345, blue: 0.314, alpha: 1)
    )
    static let textTertiary = adaptive(
        dark: UIColor(red: 0.510, green: 0.443, blue: 0.412, alpha: 1),
        light: UIColor(red: 0.604, green: 0.522, blue: 0.486, alpha: 1)
    )
    static let subtleFill = adaptive(
        dark: UIColor(red: 1.0, green: 0.95, blue: 0.92, alpha: 0.065),
        light: UIColor(red: 0.43, green: 0.28, blue: 0.23, alpha: 0.065)
    )
    static let tabBarClearance: CGFloat = 104

    static func readinessColor(_ score: Int?) -> Color {
        guard let score else { return textTertiary }
        if score < 55 { return danger }
        if score < 75 { return emberMid }
        return mint
    }

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [
                adaptive(
                    dark: UIColor(red: 0.945, green: 0.725, blue: 0.631, alpha: 1),
                    light: UIColor(red: 0.835, green: 0.522, blue: 0.443, alpha: 1)
                ),
                adaptive(
                    dark: UIColor(red: 0.788, green: 0.482, blue: 0.396, alpha: 1),
                    light: UIColor(red: 0.635, green: 0.314, blue: 0.255, alpha: 1)
                )
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var cardGradient: LinearGradient {
        LinearGradient(
            colors: [surfaceElevated, surface],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var rimGradient: LinearGradient {
        LinearGradient(
            colors: [border, borderSubtle, mint.opacity(0.18)],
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
                            ? LinearGradient(colors: [Theme.mint.opacity(0.45), Theme.borderSubtle, Theme.mint.opacity(0.24)], startPoint: .topLeading, endPoint: .bottomTrailing)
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
    @Environment(\.colorScheme) private var colorScheme
    var height: CGFloat = 195
    var opacity: Double = 0.78
    var tintOpacity: Double = 0.0

    var body: some View {
        let imageName = colorScheme == .dark ? "MountainDuskDark" : "MountainSunriseLight"
        ZStack(alignment: .bottom) {
            if tintOpacity > 0 {
                RadialGradient(
                    colors: [Theme.mint.opacity(tintOpacity), Color.clear],
                    center: .top,
                    startRadius: 8,
                    endRadius: height * 1.15
                )
            }
            Image(imageName)
                .resizable()
                .scaledToFill()
                .frame(height: height)
                .clipped()
                .opacity(opacity)
            LinearGradient(
                colors: [Color.clear, Theme.bg.opacity(0.55), Theme.bg],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: height * 0.62)
        }
        .frame(height: height)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct AtmosphericBottomBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    var height: CGFloat = 210
    var opacity: Double = 0.68

    var body: some View {
        let imageName = colorScheme == .dark ? "MountainDuskDark" : "MountainSunriseLight"
        ZStack(alignment: .top) {
            Image(imageName)
                .resizable()
                .scaledToFill()
                .frame(height: height)
                .clipped()
                .opacity(opacity)
            LinearGradient(
                colors: [Theme.bg, Theme.bg.opacity(0.60), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: height * 0.62)
        }
        .frame(height: height)
        .ignoresSafeArea(edges: .bottom)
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
                .fill(Theme.mintTint)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 1)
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
                    .fill(level <= intensity.bars ? Theme.mint : Theme.textTertiary.opacity(0.32))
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
                        .fill(Theme.border)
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
                        .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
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
                .fill(Theme.surface)
                .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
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
                    .foregroundStyle(isSelected ? Theme.mint : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) {
                        if isSelected {
                            Capsule()
                                .fill(Theme.mint)
                                .frame(width: 24, height: 2.5)
                                .shadow(color: Theme.mint.opacity(0.65), radius: 4)
                                .offset(y: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Theme.bg.opacity(0.76))
                .overlay(alignment: .top) {
                    Rectangle().fill(Theme.borderSubtle).frame(height: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
        )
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

/// Editorial uppercase tracked section label used consistently across all 5 tabs.
struct EditorialSectionKicker: View {
    let title: String
    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(2.2)
            .foregroundStyle(Theme.mint)
    }
}

/// Subtle warm hairline divider that replaces heavy nested card borders.
struct EditorialHairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.borderSubtle)
            .frame(height: 0.7)
    }
}

/// Adaptive circular icon button used in top bars across all tabs.
struct EditorialIconButton: View {
    let symbol: String
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.41, weight: .semibold))
            .foregroundStyle(Theme.mint)
            .frame(width: size, height: size)
            .background(
                Circle()
                    .fill(Theme.surface.opacity(0.86))
                    .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
            )
    }
}
