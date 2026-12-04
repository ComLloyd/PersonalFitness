import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import FitnessCore

struct PreferenceSwitch: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let key: WritableKeyPath<Preferences, Bool>
    var body: some View {
        Toggle(title, isOn: Binding(get: { store.data.preferences[keyPath: key] }, set: { value in store.update { $0.preferences[keyPath: key] = value } }))
    }
}

struct ProfileView: View {
    @EnvironmentObject var store: AppStore
    @State private var editingIdentity = false
    @State private var revisingProgram = false

    private let avatarChoices = [
        "figure.run", "figure.strengthtraining.traditional", "figure.hiking",
        "figure.yoga", "bicycle", "bolt.fill", "flame.fill", "heart.fill"
    ]

    var body: some View {
        let prefs = store.data.preferences
        let training = store.data.training
        let program = training.programSummary(now: Date())
        let index = ActivityIndex(training: training, activity: store.data.activity)
        let streak = index.streak(asOf: Date(), recoveryDays: store.data.activity.recoveryDays)
        let displayName = prefs.displayName.trimmingCharacters(in: .whitespacesAndNewlines)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Personal Profile Hero Card
                VStack(spacing: 16) {
                    HStack(spacing: 14) {
                        Button { editingIdentity = true } label: {
                            ZStack {
                                Circle()
                                    .fill(Theme.mintTint)
                                    .frame(width: 60, height: 60)
                                    .overlay(Circle().strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1.5))
                                if !displayName.isEmpty {
                                    Text(String(displayName.prefix(1)).uppercased())
                                        .font(.title2.weight(.bold))
                                        .foregroundStyle(Theme.mint)
                                } else {
                                    Image(systemName: prefs.avatarSymbol)
                                        .font(.title2.weight(.semibold))
                                        .foregroundStyle(Theme.mint)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit profile name and avatar")

                        VStack(alignment: .leading, spacing: 3) {
                            Text(displayName.isEmpty ? "Personal Athlete" : displayName)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(training.profile.experience.rawValue) · \(training.profile.locations.first { $0.id == training.profile.locationID }?.name ?? "Bodyweight")")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Button { editingIdentity = true } label: {
                            Text("Edit")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Theme.mintTint))
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        profileStat("Workouts", "\(training.history.count)")
                        profileStat("Streak", "\(streak.current)d")
                        profileStat("Records", "\(index.records.count)")
                        profileStat("Active", "\(streak.activeDays)d")
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: 22, highlighted: true)

                // Active Program Summary + Regenerate
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(program.phase.rawValue.uppercased()) PHASE · WEEK \(program.currentWeek)/\(program.totalWeeks)")
                                .font(.caption2.weight(.bold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.mint)
                            Text(program.name)
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                        }
                        Spacer()
                        Text("\(program.daysPerWeek)d/wk")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Button {
                        revisingProgram = true
                    } label: {
                        HStack {
                            Image(systemName: "sparkles")
                            Text("Revise goals or regenerate program")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)

                    Text("Rebuilding your program never deletes workout, nutrition, or health history.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(16)
                .glassCard(cornerRadius: 20)

                // Training & Experience Settings
                profileSection("TRAINING & EXPERIENCE") {
                    NavigationLink { TrainingSettingsView() } label: {
                        profileRow(icon: "dumbbell.fill", title: "Training profile", subtitle: "Goals, schedule, equipment & restrictions")
                    }
                    dividerLine
                    NavigationLink { AudioCoachSettingsView() } label: {
                        profileRow(icon: "speaker.wave.2.fill", title: "Audio & sound design", subtitle: prefs.audioCoach.masterEnabled ? "\(prefs.audioCoach.frequency.rawValue) coaching · SFX active" : "Muted")
                    }
                    dividerLine
                    NavigationLink { ReminderSettings() } label: {
                        profileRow(icon: "bell.badge.fill", title: "Reminders & Live Activity", subtitle: "Workout alerts, rest timers & Lock Screen")
                    }
                }

                // Health, Fuel & Display
                profileSection("HEALTH, FUEL & UNITS") {
                    NavigationLink { ActivityHealthView() } label: {
                        profileRow(icon: "heart.text.square.fill", title: "Apple Health & check-ins", subtitle: "Sync sleep, steps, XML import & HR zones")
                    }
                    dividerLine
                    NavigationLink { NutritionSettingsView() } label: {
                        profileRow(icon: "fork.knife", title: "Dietary preferences & tools", subtitle: store.data.nutrition.preferences.diet.rawValue)
                    }
                    dividerLine
                    HStack {
                        Label("Use metric units (kg, km, mL)", systemImage: "ruler")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Toggle("", isOn: Binding(get: { prefs.metric }, set: { v in store.update { $0.preferences.metric = v } }))
                            .labelsHidden()
                    }
                    .padding(.vertical, 4)
                    dividerLine
                    HStack {
                        Label("Show levels & milestones", systemImage: "medal.fill")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Toggle("", isOn: Binding(get: { prefs.showLevels }, set: { v in store.update { $0.preferences.showLevels = v } }))
                            .labelsHidden()
                    }
                    .padding(.vertical, 4)
                }

                // AI Coach, Privacy & Local Data
                profileSection("AI COACH & LOCAL DATA") {
                    NavigationLink { CoachSettings() } label: {
                        profileRow(icon: "sparkles", title: "AI Coach & privacy", subtitle: CoachModels.available ? "Apple Intelligence on-device available" : "Offline deterministic engine + optional free key")
                    }
                    dividerLine
                    NavigationLink { BackupView() } label: {
                        profileRow(icon: "externaldrive.fill", title: "Backup & restore", subtitle: "Export JSON snapshot or roll back safely")
                    }
                    dividerLine
                    NavigationLink { NearbyTransferView() } label: {
                        profileRow(icon: "iphone.and.arrow.forward", title: "Transfer to another iPhone", subtitle: "Local peer-to-peer journal snapshot")
                    }
                }

                Text("Local-first profile stored privately on this iPhone. Preserved across SideStore updates and 7-day refreshes.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .darkScreenBackground()
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editingIdentity) {
            NavigationStack {
                ProfileIdentityEditor(avatarChoices: avatarChoices)
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .fullScreenCover(isPresented: $revisingProgram) {
            OnboardingView(isRevising: true) {
                revisingProgram = false
            }
        }
    }

    private var dividerLine: some View {
        Divider().overlay(Color.white.opacity(0.06))
    }

    private func profileSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .tracking(0.8)
                .foregroundStyle(Theme.textSecondary)
                .padding(.leading, 4)
            VStack(spacing: 10) {
                content()
            }
            .padding(14)
            .glassCard(cornerRadius: 20)
        }
    }

    private func profileStat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private func profileRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            WorkoutIconTile(symbol: icon, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.vertical, 2)
    }
}

private struct ProfileIdentityEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let avatarChoices: [String]
    @State private var name = ""
    @State private var symbol = "figure.run"

    var body: some View {
        Form {
            Section("Display name") {
                TextField("Your first name", text: $name)
            }
            Section("Avatar symbol") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                    ForEach(avatarChoices, id: \.self) { icon in
                        let selected = symbol == icon
                        Button {
                            symbol = icon
                        } label: {
                            Image(systemName: icon)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(selected ? Color.black : Theme.mint)
                                .frame(width: 52, height: 52)
                                .background(Circle().fill(selected ? Theme.mint : Theme.mintTint))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .darkListStyle()
        .navigationTitle("Edit profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    store.update {
                        $0.preferences.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        $0.preferences.avatarSymbol = symbol
                    }
                    dismiss()
                }
            }
        }
        .onAppear {
            name = store.data.preferences.displayName
            symbol = store.data.preferences.avatarSymbol
        }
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
        }.darkListStyle().navigationTitle("Reminders").navigationBarTitleDisplayMode(.inline).task { await checkPermission() }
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
        }.darkListStyle().navigationTitle("Backups").navigationBarTitleDisplayMode(.inline)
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
