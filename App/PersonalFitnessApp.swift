import SwiftUI
import FitnessCore

@main
struct PersonalFitnessApp: App {
    @StateObject private var store = AppStore()
    var body: some Scene {
        WindowGroup { JournalRoot().environmentObject(store) }
    }
}

enum JournalTab: String, CaseIterable {
    case today = "Today", train = "Train", bodyMap = "Body", nutrition = "Nutrition", activity = "Activity"
    var icon: String {
        switch self {
        case .today: return "sun.max"
        case .train: return "dumbbell"
        case .bodyMap: return "figure.stand"
        case .nutrition: return "fork.knife"
        case .activity: return "calendar"
        }
    }
}

struct JournalRoot: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = JournalTab.today
    @State private var panel: Panel?
    private enum Panel: String, Identifiable { case profile, coach; var id: Self { self } }
    var body: some View {
        Group {
            if !store.available {
                ContentUnavailableView {
                    Label("Journal unavailable", systemImage: "lock.doc")
                } description: { Text(store.issue ?? "Unlock your phone and try opening the journal again.") }
                actions: { Button("Try again") { store.open() } }
            } else if !store.data.preferences.onboarded {
                OnboardingView()
            } else {
                TabView(selection: $tab) {
                    ForEach(JournalTab.allCases, id: \.self) { item in
                        NavigationStack {
                            screen(item)
                                .toolbar {
                                    if item == .today {
                                        ToolbarItem(placement: .topBarLeading) {
                                            Button { panel = .profile } label: { Image(systemName: "person.crop.circle") }
                                                .accessibilityLabel("Profile and settings")
                                        }
                                    }
                                    ToolbarItem(placement: .topBarTrailing) {
                                        Button { panel = .coach } label: { Image(systemName: "bubble.left.and.text.bubble.right") }
                                            .accessibilityLabel("Open coach")
                                    }
                                }
                        }
                        .tabItem { Label(item.rawValue, systemImage: item.icon) }.tag(item)
                    }
                }
            }
        }
        .tint(Color("AccentColor"))
        .sheet(item: $panel) { selection in
            NavigationStack {
                Group {
                    switch selection { case .profile: ProfileView(); case .coach: CoachView() }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { panel = nil } } }
            }
        }
        .alert("Journal needs attention", isPresented: Binding(get: { store.issue != nil && store.available }, set: { if !$0 { store.issue = nil } })) {
            Button("OK") { store.issue = nil }
        } message: { Text(store.issue ?? "") }
        .task { store.refreshPlan() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { store.refreshPlan() } }
        .onOpenURL { url in if url.scheme == "fitnessjournal" && url.host == "workout" { tab = .train } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in store.refreshPlan() }
        .onReceive(NotificationCenter.default.publisher(for: .openTrainingTab)) { _ in tab = .train }
        .task(id: WorkoutPresentation(store.data)) { await WorkoutServices.sync(WorkoutPresentation(store.data)) }
        .task(id: ReminderSchedule(store.data)) { await ReminderService.sync(ReminderSchedule(store.data)) }
    }
    @ViewBuilder private func screen(_ item: JournalTab) -> some View {
        switch item {
        case .today: TodayView()
        case .train: TrainingView()
        case .bodyMap: BodyView()
        case .nutrition: NutritionView()
        case .activity: ActivityView()
        }
    }
}
extension Notification.Name { static let openTrainingTab = Notification.Name("journal.openTrainingTab") }
