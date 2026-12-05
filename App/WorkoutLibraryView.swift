import SwiftUI
import FitnessCore

/// Browseable Workout Discovery & Library Hub — accessible from Today & Plan without adding a 6th tab.
struct WorkoutLibraryView: View {
    @EnvironmentObject var store: AppStore
    var onStartLive: () -> Void = {}

    @State private var selectedCategory: WorkoutCategory = .all
    @State private var durationFilter: WorkoutDurationFilter = .any
    @State private var difficultyFilter: TrainingExperience? = nil
    @State private var bodyweightOnly = false
    @State private var favoritesOnly = false
    @State private var search = ""
    @State private var pendingTemplate: WorkoutTemplate?
    @State private var confirmReplace = false

    private let featuredCategories: [WorkoutCategory] = [
        .all, .fatLoss, .fullBody, .upper, .lower, .push, .pull, .core,
        .strength, .hypertrophy, .athletic, .calisthenics,
        .cardio, .running, .walking, .cycling,
        .mobility, .flexibility, .warmup, .cooldown, .recovery,
        .bodyweight, .home, .gym, .short
    ]

    var body: some View {
        let favorites = store.data.preferences.favoriteTemplateIDs
        let filtered = WorkoutCatalog.filter(
            category: selectedCategory,
            duration: durationFilter,
            difficulty: difficultyFilter,
            bodyweightOnly: bodyweightOnly,
            favoritesOnly: favoritesOnly,
            favoriteIDs: favorites,
            query: search
        )

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Search bar
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Theme.textTertiary)
                    TextField("Search workouts, goals, or styles...", text: $search)
                        .foregroundStyle(Theme.textPrimary)
                    if !search.isEmpty {
                        Button { search = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .glassCard(cornerRadius: 16)

                // Category chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(featuredCategories) { cat in
                            let active = selectedCategory == cat
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) { selectedCategory = cat }
                            } label: {
                                Text(cat.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(active ? Color.black : Theme.textSecondary)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(active ? Theme.mint : Color.white.opacity(0.06))
                                            .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Compact Filter Row (Favorites, Duration, Difficulty, Bodyweight)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterTogglePill(
                            title: "Favorites",
                            icon: favoritesOnly ? "heart.fill" : "heart",
                            active: favoritesOnly
                        ) {
                            favoritesOnly.toggle()
                        }

                        filterTogglePill(
                            title: "Bodyweight",
                            icon: "figure.stand",
                            active: bodyweightOnly
                        ) {
                            bodyweightOnly.toggle()
                        }

                        Menu {
                            ForEach(WorkoutDurationFilter.allCases) { d in
                                Button {
                                    durationFilter = d
                                } label: {
                                    if durationFilter == d { Label(d.rawValue, systemImage: "checkmark") }
                                    else { Text(d.rawValue) }
                                }
                            }
                        } label: {
                            filterMenuLabel(title: durationFilter == .any ? "Duration" : durationFilter.rawValue, active: durationFilter != .any)
                        }

                        Menu {
                            Button("Any level") { difficultyFilter = nil }
                            ForEach(TrainingExperience.allCases, id: \.self) { level in
                                Button {
                                    difficultyFilter = level
                                } label: {
                                    if difficultyFilter == level { Label(level.rawValue, systemImage: "checkmark") }
                                    else { Text(level.rawValue) }
                                }
                            }
                        } label: {
                            filterMenuLabel(title: difficultyFilter?.rawValue ?? "Level", active: difficultyFilter != nil)
                        }
                    }
                }

                // Results count
                Text("\(filtered.count) \(filtered.count == 1 ? "WORKOUT" : "WORKOUTS")")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 4)

                if filtered.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.title2)
                            .foregroundStyle(Theme.textTertiary)
                        Text("No matching workouts")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Button("Clear filters") {
                            selectedCategory = .all
                            durationFilter = .any
                            difficultyFilter = nil
                            bodyweightOnly = false
                            favoritesOnly = false
                            search = ""
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .glassCard(cornerRadius: 20)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(filtered) { template in
                            templateCard(template, isFavorite: favorites.contains(template.id))
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Workout Library")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard previous & start this", role: .destructive) {
                if let template = pendingTemplate {
                    var ok = false
                    store.update { ok = $0.training.startTemplate(template, forceReplaceActive: true) }
                    pendingTemplate = nil
                    if ok { onStartLive() }
                }
            }
            Button("Resume current workout") {
                pendingTemplate = nil
                onStartLive()
            }
        }
    }

    private func templateCard(_ template: WorkoutTemplate, isFavorite: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                WorkoutIconTile(symbol: template.symbol, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(template.subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                Button {
                    store.update { state in
                        if state.preferences.favoriteTemplateIDs.contains(template.id) {
                            state.preferences.favoriteTemplateIDs.remove(template.id)
                        } else {
                            state.preferences.favoriteTemplateIDs.insert(template.id)
                        }
                    }
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isFavorite ? Theme.mint : Theme.textTertiary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.05)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
            }

            HStack(spacing: 12) {
                Label("\(template.minutes) min", systemImage: "clock")
                Label("\(template.exerciseIDs.count) exercises", systemImage: "list.bullet")
                Label(template.equipment.isEmpty ? "Bodyweight" : template.equipment.map(\.rawValue).joined(separator: ", "), systemImage: "dumbbell")
                    .lineLimit(1)
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 10) {
                Text(template.difficulty.rawValue)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.mintTint))

                Spacer()

                Button {
                    var ok = false
                    store.update { ok = $0.training.startTemplate(template) }
                    if ok {
                        onStartLive()
                    } else if store.data.training.active != nil {
                        pendingTemplate = template
                        confirmReplace = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.caption2)
                        Text("Start")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
    }

    private func filterTogglePill(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(active ? Color.black : Theme.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(active ? Theme.mint : Color.white.opacity(0.05))
                    .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.borderSubtle, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func filterMenuLabel(title: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(active ? Theme.mint : Theme.textSecondary)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(active ? Theme.mintTint : Color.white.opacity(0.05))
                .overlay(Capsule().strokeBorder(active ? Theme.mint.opacity(0.4) : Theme.borderSubtle, lineWidth: 1))
        )
    }
}
