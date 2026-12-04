import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Your training journal", systemImage: "figure.strengthtraining.traditional")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.vertical, 8)
                    Text("Choose when, where and how you want to train. Your first week is built from these choices.").foregroundStyle(.secondary)
                }
                Section("Personalize your week") {
                    NavigationLink("Goals, schedule and equipment") { TrainingSettingsView() }
                    NavigationLink("Food preferences and allergies") { NutritionSettingsView() }
                    NavigationLink("Health data and check-in") { ActivityHealthView() }
                }
                Section {
                    PreferenceSwitch(title: "Use metric units", key: \.metric)
                    NavigationLink("Audio coaching") { AudioCoachSettingsView() }
                    NavigationLink("Reminders") { ReminderSettings() }
                }
                Section {
                    Button {
                        store.update {
                            $0.preferences.onboarded = true
                            $0.refreshPlan(now: Date())
                        }
                    } label: {
                        Text("Build my week")
                            .font(.headline)
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                } footer: { Text("You can change every choice in Profile.") }
            }
            .darkListStyle()
            .navigationTitle("Getting started").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct PreferenceSwitch: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let key: WritableKeyPath<Preferences, Bool>
    var body: some View {
        Toggle(title, isOn: Binding(get: { store.data.preferences[keyPath: key] }, set: { value in store.update { $0.preferences[keyPath: key] = value } }))
    }
}

struct ProfileView: View {
    var body: some View {
        Form {
            Section("Personalization") {
                NavigationLink("Training profile") { TrainingSettingsView() }
                NavigationLink("Diet and allergies") { NutritionSettingsView() }
                NavigationLink("Health data and check-in") { ActivityHealthView() }
                PreferenceSwitch(title: "Use metric units", key: \.metric)
                PreferenceSwitch(title: "Show levels and milestones", key: \.showLevels)
            }
            Section("Preferences") {
                NavigationLink("Audio coaching") { AudioCoachSettingsView() }
                NavigationLink("Reminders and live workout") { ReminderSettings() }
                NavigationLink("Coach and privacy") { CoachSettings() }
            }
            Section("Journal") {
                NavigationLink("Back up or restore") { BackupView() }
                NavigationLink("Transfer to another phone") { NearbyTransferView() }
            }
        }
        .darkListStyle()
        .navigationTitle("Profile").navigationBarTitleDisplayMode(.inline)
    }
}

struct ReminderSettings: View {
    @EnvironmentObject var store: AppStore
    @State private var permission = UNAuthorizationStatus.notDetermined
    var body: some View {
        Form {
            Section {
                Button(permission == .denied ? "Open notification settings" : "Allow notifications") {
                    Task {
                        if permission == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                            await UIApplication.shared.open(url)
                        } else {
                            do { _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.sound]) }
                            catch { store.issue = error.localizedDescription }
                        }
                        await checkPermission()
                        await ReminderService.sync(ReminderSchedule(store.data))
                    }
                }.disabled(permission == .authorized || permission == .provisional)
                PreferenceSwitch(title: "Upcoming workouts", key: \.workoutReminder)
                DatePicker("Reminder time", selection: Binding(get: {
                    Calendar.current.date(bySettingHour: store.data.preferences.reminderHour, minute: store.data.preferences.reminderMinute, second: 0, of: Date()) ?? Date()
                }, set: { date in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                    store.update { $0.preferences.reminderHour = parts.hour ?? 18; $0.preferences.reminderMinute = parts.minute ?? 0 }
                }), displayedComponents: .hourAndMinute)
                PreferenceSwitch(title: "End of a rest timer", key: \.restReminder)
                PreferenceSwitch(title: "Recovery check-ins", key: \.recoveryReminder)
                PreferenceSwitch(title: "Training milestones", key: \.milestoneReminder)
            } footer: { Text("Each upcoming session gets one reminder. A rest timer follows the last set you confirmed.") }
            #if WORKOUT_LIVE
            Section { PreferenceSwitch(title: "Show active workout on Lock Screen", key: \.liveWorkout) }
            #endif
        }.darkListStyle().navigationTitle("Reminders").task { await checkPermission() }
    }
    private func checkPermission() async { permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
}

private struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw StorageError.invalid }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BackupView: View {
    @EnvironmentObject var store: AppStore
    @State private var export = false
    @State private var importing = false
    @State private var candidate: Data?
    @State private var document: BackupFile?
    @State private var undo = false
    var body: some View {
        List {
            Section {
                Button("Export backup to Files") {
                    do { document = BackupFile(data: try Archive.encode(store.data)); export = true }
                    catch { store.issue = error.localizedDescription }
                }
                Button("Import a backup") { importing = true }
                Button("Recover the journal from before a restore") { undo = true }
            } footer: { Text("A backup includes workouts, meals, health readings and routes. Choose a private location in Files. Coach credentials stay in Keychain.") }
        }.darkListStyle().navigationTitle("Backups")
        .fileExporter(isPresented: $export, document: document, contentType: .json, defaultFilename: "Fitness journal backup") { result in
            if case .failure(let error) = result { store.issue = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= Archive.limit else { throw StorageError.oversized }
                let bytes = try Data(contentsOf: url)
                _ = try Archive.decode(bytes)
                candidate = bytes
            } catch { store.issue = error.localizedDescription }
        }
        .confirmationDialog("Replace this journal with the backup?", isPresented: Binding(get: { candidate != nil }, set: { if !$0 { candidate = nil } })) {
            Button("Restore backup", role: .destructive) { if let candidate { store.restore(candidate) }; candidate = nil }
        } message: { Text("Your current journal will be kept as a restore point on this phone.") }
        .confirmationDialog("Return to the previous restore point?", isPresented: $undo) {
            Button("Restore previous journal", role: .destructive) { store.undoRestore() }
        }
    }
}
