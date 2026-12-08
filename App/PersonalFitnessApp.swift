import SwiftUI
import FitnessCore

@main
struct PersonalFitnessApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var account = AccountService()

    init() {
        UITabBar.appearance().isHidden = true
    }

    var body: some Scene {
        WindowGroup {
            JournalRoot()
                .environmentObject(store)
                .environmentObject(account)
                .preferredColorScheme(preferredScheme)
        }
    }

    private var preferredScheme: ColorScheme? {
        switch store.data.preferences.appearance {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

enum JournalTab: String, CaseIterable, Hashable {
    case today = "Today"
    case fuel = "Fuel"
    case log = "Log"

    var icon: String {
        switch self {
        case .today: return "house"
        case .fuel: return "fork.knife"
        case .log: return "chart.bar"
        }
    }

    var selectedIcon: String {
        switch self {
        case .today: return "house"
        case .fuel: return "fork.knife"
        case .log: return "chart.bar.fill"
        }
    }
}

struct JournalRoot: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var account: AccountService
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = JournalTab.today
    @State private var showingProfile = false
    @State private var showingLiveWorkout = false
    @State private var showingFreshStart = false

    var body: some View {
        Group {
            if showingFreshStart {
                FreshStartResetSheet {
                    showingFreshStart = false
                }
            } else if !account.isSignedIn {
                AuthView()
            } else if !store.available {
                ContentUnavailableView {
                    Label("Journal unavailable", systemImage: "lock.doc")
                } description: {
                    Text(store.issue ?? "Unlock your phone and try opening the journal again.")
                } actions: {
                    Button("Try again") { store.open(accountID: account.currentUserID) }
                        .buttonStyle(.borderedProminent)
                }
                .darkScreenBackground()
            } else if !store.data.preferences.onboarded {
                OnboardingView()
            } else {
                ZStack(alignment: .bottom) {
                    Group {
                        switch tab {
                        case .today:
                            NavigationStack {
                                TodayView(
                                    onOpenProfile: { showingProfile = true },
                                    onOpenCoach: { showingProfile = true },
                                    onOpenLiveWorkout: { showingLiveWorkout = true }
                                )
                            }
                        case .fuel:
                            NavigationStack { NutritionView() }
                        case .log:
                            NavigationStack {
                                ActivityView(onStartLiveWorkout: { showingLiveWorkout = true })
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    LiquidGlassTabBar(selection: $tab)
                }
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .darkScreenBackground()
            }
        }
        .tint(Theme.mint)
        .fullScreenCover(isPresented: $showingProfile) {
            NavigationStack {
                ProfileView(onClose: { showingProfile = false })
            }
            .tint(Theme.mint)
        }
        .fullScreenCover(isPresented: $showingLiveWorkout) {
            NavigationStack {
                if let active = store.data.training.active {
                    TrainingLiveView(workout: active, onClose: { showingLiveWorkout = false })
                } else {
                    Theme.bg.ignoresSafeArea().onAppear { showingLiveWorkout = false }
                }
            }
            .tint(Theme.mint)
        }
        .alert("Journal needs attention", isPresented: Binding(get: { store.issue != nil && store.available }, set: { if !$0 { store.issue = nil } })) {
            Button("OK") { store.issue = nil }
        } message: {
            Text(store.issue ?? "")
        }
        .task { await bootstrap() }
        .onChange(of: account.currentUserID) { _, newUID in
            if let newUID {
                store.open(accountID: newUID)
                store.refreshPlan()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await account.refreshSessionIfNeeded() }
                store.refreshPlan()
            }
        }
        .onOpenURL { url in
            if url.scheme == "fitnessjournal" && url.host == "workout" {
                if store.data.training.active != nil {
                    showingLiveWorkout = true
                } else {
                    tab = .today
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in store.refreshPlan() }
        .onReceive(NotificationCenter.default.publisher(for: .openTrainingTab)) { _ in
            if store.data.training.active != nil {
                showingLiveWorkout = true
            } else {
                tab = .today
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openCoachChat)) { _ in
            tab = .today
        }
        .task(id: WorkoutPresentation(store.data)) { await WorkoutServices.sync(WorkoutPresentation(store.data)) }
        .task(id: ReminderSchedule(store.data)) { await ReminderService.sync(ReminderSchedule(store.data)) }
    }

    @MainActor
    private func bootstrap() async {
        if FreshStartManager.shouldOfferOneTimeReset(hasLegacyData: store.hasLegacyPreV3Data) {
            showingFreshStart = true
        }
        if let uid = account.currentUserID, store.activeAccountID != uid {
            store.open(accountID: uid)
        }
        await account.refreshSessionIfNeeded()
        store.refreshPlan()
        #if HEALTHKIT
        if UserDefaults.standard.bool(forKey: "personalFitness.healthKitAuthorized") {
            if let imported = try? await ActivityHealthKit.sync() {
                store.update { data in
                    let training = data.training
                    _ = imported.apply(to: &data.activity, training: training)
                }
            }
        }
        #endif
    }
}

extension Notification.Name {
    static let openTrainingTab = Notification.Name("journal.openTrainingTab")
    static let openCoachChat = Notification.Name("journal.openCoachChat")
}
