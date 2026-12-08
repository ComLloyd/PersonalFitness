import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UserNotifications
import FitnessCore

struct PreferenceSwitch: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let key: WritableKeyPath<Preferences, Bool>
    var body: some View {
        Toggle(title, isOn: Binding(get: { store.data.preferences[keyPath: key] }, set: { value in store.update { $0.preferences[keyPath: key] = value } }))
            .tint(Theme.mint)
    }
}

/// Final approved Settings screen: misty mountain header, centered avatar with mint ring & pencil edit,
/// centered display name, centered verified email, and 5 minimal centered rows with dynamic scroll-fade.
struct ProfileView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var account: AccountService
    var onClose: () -> Void = {}

    @State private var editingIdentity = false
    @State private var confirmLogout = false

    var body: some View {
        let prefs = store.data.preferences
        let displayName = prefs.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let shownName = displayName.isEmpty ? (account.session?.user.displayName ?? "Personal Athlete") : displayName
        let email = account.currentEmail.isEmpty ? "Not signed in" : account.currentEmail

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 185, tintOpacity: 0.24)

            GeometryReader { outer in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        // Top bar: circular < back + centered Settings title
                        ZStack {
                            HStack {
                                Button(action: onClose) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Theme.mint)
                                        .frame(width: 40, height: 40)
                                        .background(
                                            Circle()
                                                .fill(Theme.surface.opacity(0.85))
                                                .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Close settings")
                                Spacer()
                            }

                            Text("Settings")
                                .font(.system(size: 20, weight: .semibold, design: .serif))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 10)

                        // Centered circular avatar with copper/terracotta ring + bottom-right pencil button
                        ZStack(alignment: .bottomTrailing) {
                            Group {
                                if let data = store.avatarImageData, let uiImage = UIImage(data: data) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Image(colorScheme == .dark ? "MountainDuskDark" : "MountainSunriseLight")
                                        .resizable()
                                        .scaledToFill()
                                }
                            }
                            .frame(width: 144, height: 144)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(Theme.mint, lineWidth: 2))
                            .shadow(color: Theme.mint.opacity(0.24), radius: 14, y: 2)

                            Button { editingIdentity = true } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 36, height: 36)
                                    .background(
                                        Circle()
                                            .fill(Theme.surfaceElevated)
                                            .overlay(Circle().strokeBorder(Theme.mint.opacity(0.55), lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                            .offset(x: -2, y: -2)
                            .accessibilityLabel("Edit profile photo and name")
                        }
                        .padding(.top, 30)

                        // Centered Display Name & Verified Email
                        Text(shownName)
                            .font(.system(size: 28, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.top, 20)

                        HStack(spacing: 6) {
                            Text(email)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                            if account.isEmailVerified {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.mint)
                                    .accessibilityLabel("Verified email")
                            }
                        }
                        .padding(.top, 6)

                        // Theme Switcher: Dark | Light | System
                        SegmentedGlassControl(
                            selection: Binding(
                                get: { store.data.preferences.appearance },
                                set: { mode in store.update { $0.preferences.appearance = mode } }
                            )
                        ) { $0.rawValue }
                        .padding(.horizontal, 42)
                        .padding(.top, 18)

                        // Quick Units Toggle: lb | kg
                        HStack(spacing: 8) {
                            ForEach([false, true], id: \.self) { isMetric in
                                let active = store.data.preferences.metric == isMetric
                                Button {
                                    store.update { $0.preferences.metric = isMetric }
                                } label: {
                                    Text(isMetric ? "kg / cm" : "lb / in")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(
                                            Capsule()
                                                .fill(active ? Theme.mint : Theme.subtleFill)
                                                .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 68)
                        .padding(.top, 10)

                        // Centered Settings List with dynamic scroll-fade
                        VStack(spacing: 0) {
                            ScrollFadeRow(viewportHeight: outer.size.height, baseIndex: 0) {
                                NavigationLink { TrainingView() } label: {
                                    minimalRow(icon: "calendar", title: "Weekly Plan", destructive: false)
                                }
                                .buttonStyle(.plain)
                            }

                            minimalDivider

                            ScrollFadeRow(viewportHeight: outer.size.height, baseIndex: 1) {
                                NavigationLink { TrainingHubSettingsView() } label: {
                                    minimalRow(icon: "dumbbell", title: "Training", destructive: false)
                                }
                                .buttonStyle(.plain)
                            }

                            minimalDivider

                            ScrollFadeRow(viewportHeight: outer.size.height, baseIndex: 1) {
                                NavigationLink { ReminderSettings() } label: {
                                    minimalRow(icon: "bell", title: "Reminders", destructive: false)
                                }
                                .buttonStyle(.plain)
                            }

                            minimalDivider

                            ScrollFadeRow(viewportHeight: outer.size.height, baseIndex: 2) {
                                NavigationLink { AudioCoachSettingsView() } label: {
                                    minimalRow(icon: "speaker.wave.2", title: "Audio", destructive: false)
                                }
                                .buttonStyle(.plain)
                            }

                            minimalDivider

                            ScrollFadeRow(viewportHeight: outer.size.height, baseIndex: 3) {
                                NavigationLink { AdvancedSettingsView() } label: {
                                    minimalRow(icon: "slider.horizontal.3", title: "Advanced", destructive: false)
                                }
                                .buttonStyle(.plain)
                            }

                            minimalDivider

                            ScrollFadeRow(viewportHeight: outer.size.height, baseIndex: 4) {
                                Button {
                                    confirmLogout = true
                                } label: {
                                    minimalRow(icon: "rectangle.portrait.and.arrow.right", title: "Log Out", destructive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 34)
                        .padding(.horizontal, 42)
                        .padding(.bottom, 120)
                    }
                    .frame(minHeight: outer.size.height + 60)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $editingIdentity) {
            NavigationStack {
                ProfileIdentityEditor()
            }
            .tint(Theme.mint)
        }
        .confirmationDialog("Log out of your account?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Log Out", role: .destructive) {
                onClose()
                Task { await account.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your local journal remains safely stored on this iPhone for this account.")
        }
    }

    private var minimalDivider: some View {
        Rectangle()
            .fill(Theme.borderSubtle)
            .frame(height: 0.7)
            .padding(.horizontal, 12)
    }

    private func minimalRow(icon: String, title: String, destructive: Bool) -> some View {
        HStack(spacing: 14) {
            Spacer(minLength: 0)
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(destructive ? Theme.danger : Theme.mint)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(destructive ? Theme.danger : Theme.textPrimary)
            if !destructive {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.leading, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 21)
        .contentShape(Rectangle())
    }
}

/// Applies subtle progressive scroll-based opacity fade to lower Settings rows, becoming 100% opaque as you scroll toward them.
private struct ScrollFadeRow<Content: View>: View {
    let viewportHeight: CGFloat
    let baseIndex: Int
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .background(
                GeometryReader { proxy in
                    Color.clear
                }
            )
            .visualEffect { effect, proxy in
                let midY = proxy.frame(in: .global).midY
                let fadeStart = viewportHeight * 0.64
                let fadeEnd = viewportHeight * 0.96
                let t = max(0, min(1, (midY - fadeStart) / max(1, fadeEnd - fadeStart)))
                let opacity = 1.0 - (0.58 * t)
                return effect.opacity(opacity)
            }
    }
}

/// Training Hub inside Settings → Training
struct TrainingHubSettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var revisingProgram = false

    var body: some View {
        let program = store.data.training.programSummary(now: Date())
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(program.phase.rawValue.uppercased()) PHASE · WEEK \(program.currentWeek)/\(program.totalWeeks)")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)
                    Text(program.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(program.daysPerWeek) days/week · \(store.data.training.profile.maxMinutes) min target")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)

                    Button { revisingProgram = true } label: {
                        HStack {
                            Image(systemName: "sparkles")
                            Text("Revise goals or regenerate program")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
                .glassCard(cornerRadius: 22, highlighted: true)

                VStack(spacing: 10) {
                    NavigationLink { TrainingSettingsView() } label: {
                        settingsNavCard(icon: "dumbbell.fill", title: "Training profile & schedule", subtitle: "Goals, weekday availability, per-day length & equipment")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { TrainingLibraryView() } label: {
                        settingsNavCard(icon: "books.vertical.fill", title: "Exercise library", subtitle: "\(store.data.training.exercises.count) exercises & custom movements")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .darkScreenBackground()
        .navigationTitle("Training")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $revisingProgram) {
            OnboardingView(isRevising: true) { revisingProgram = false }
        }
    }
}

/// Advanced Hub inside Settings → Advanced (Account, Health, Nutrition, Units, AI Coach, Backups, Transfer, Fresh Start)
struct AdvancedSettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var account: AccountService
    @State private var showingSupabaseConfig = false
    @State private var showingFreshStart = false

    var body: some View {
        let prefs = store.data.preferences
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                sectionHeader("ACCOUNT & AUTH")
                VStack(spacing: 10) {
                    Button { showingSupabaseConfig = true } label: {
                        settingsNavCard(
                            icon: "checkmark.shield.fill",
                            title: "Account & Auth Server",
                            subtitle: account.isConfigured ? "Connected · \(account.currentEmail)" : "Configure free Supabase Auth"
                        )
                    }
                    .buttonStyle(.plain)
                }

                sectionHeader("HEALTH, FUEL & UNITS")
                VStack(spacing: 10) {
                    NavigationLink { ActivityHealthView() } label: {
                        settingsNavCard(icon: "heart.text.square.fill", title: "Apple Health & check-ins", subtitle: "Sync sleep, steps, XML import & HR zones")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { NutritionSettingsView() } label: {
                        settingsNavCard(icon: "fork.knife", title: "Dietary preferences", subtitle: store.data.nutrition.preferences.diet.rawValue)
                    }
                    .buttonStyle(.plain)

                    VStack(spacing: 12) {
                        Toggle("Use metric units (kg, km, mL)", isOn: Binding(get: { prefs.metric }, set: { v in store.update { $0.preferences.metric = v } }))
                            .tint(Theme.mint)
                        Divider().overlay(Color.white.opacity(0.06))
                        Toggle("Show levels & milestones", isOn: Binding(get: { prefs.showLevels }, set: { v in store.update { $0.preferences.showLevels = v } }))
                            .tint(Theme.mint)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(16)
                    .glassCard(cornerRadius: 18)
                }

                sectionHeader("AI COACH & DATA")
                VStack(spacing: 10) {
                    NavigationLink { CoachSettings() } label: {
                        settingsNavCard(icon: "sparkles", title: "AI Coach & privacy", subtitle: CoachModels.available ? "Apple Intelligence on-device available" : "Offline deterministic engine + optional free key")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { BackupView() } label: {
                        settingsNavCard(icon: "externaldrive.fill", title: "Backup & restore", subtitle: "Export JSON snapshot or roll back safely")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { NearbyTransferView() } label: {
                        settingsNavCard(icon: "iphone.and.arrow.forward", title: "Transfer to another iPhone", subtitle: "Local peer-to-peer journal snapshot")
                    }
                    .buttonStyle(.plain)

                    Button { showingFreshStart = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.danger)
                                .frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.danger.opacity(0.14)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Fresh Start Reset")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.danger)
                                Text("Clear local test workouts, plans & logs (keeps Apple Health)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .glassCard(cornerRadius: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
            .padding(.bottom, 30)
        }
        .darkScreenBackground()
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSupabaseConfig) {
            SupabaseConfigSheet()
                .environmentObject(account)
                .tint(Theme.mint)
        }
        .fullScreenCover(isPresented: $showingFreshStart) {
            FreshStartResetSheet { showingFreshStart = false }
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.8)
            .foregroundStyle(Theme.textSecondary)
            .padding(.leading, 4)
            .padding(.top, 4)
    }
}

private func settingsNavCard(icon: String, title: String, subtitle: String) -> some View {
    HStack(spacing: 12) {
        WorkoutIconTile(symbol: icon, size: 38)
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
    .padding(14)
    .glassCard(cornerRadius: 18)
}

private struct ProfileIdentityEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selectedPhoto: PhotosPickerItem?

    var body: some View {
        let currentAvatarData = store.avatarImageData
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    VStack(spacing: 10) {
                        Group {
                            if let data = currentAvatarData, let img = UIImage(data: data) {
                                Image(uiImage: img).resizable().scaledToFill()
                            } else {
                                Image("MountainHeader").resizable().scaledToFill()
                            }
                        }
                        .frame(width: 112, height: 112)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(Theme.mint, lineWidth: 2))

                        Text("Choose profile photo")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                    }
                }
                .onChange(of: selectedPhoto) { _, item in
                    guard let item else { return }
                    Task {
                        if let raw = try? await item.loadTransferable(type: Data.self) {
                            store.saveAvatarImage(raw)
                        }
                    }
                }

                if store.avatarImageData != nil {
                    Button("Remove custom photo", role: .destructive) {
                        store.saveAvatarImage(nil)
                    }
                    .font(.caption)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("DISPLAY NAME")
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                    TextField("Your name", text: $name)
                        .padding(14)
                        .glassCard(cornerRadius: 14)
                }
            }
            .padding(20)
        }
        .darkScreenBackground()
        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    store.update {
                        $0.preferences.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    dismiss()
                }
            }
        }
        .onAppear {
            name = store.data.preferences.displayName
        }
    }
}

struct ReminderSettings: View {
    @EnvironmentObject var store: AppStore
    @State private var permission = UNAuthorizationStatus.notDetermined
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if permission != .authorized && permission != .provisional {
                    Button {
                        Task {
                            if permission == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                                await UIApplication.shared.open(url)
                            } else {
                                do { _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
                                catch { store.issue = error.localizedDescription }
                            }
                            await checkPermission()
                            await ReminderService.sync(ReminderSchedule(store.data))
                        }
                    } label: {
                        Text(permission == .denied ? "Open Notification Settings" : "Allow Notifications")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 14) {
                    PreferenceSwitch(title: "Upcoming workouts", key: \.workoutReminder)
                    Divider().overlay(Theme.borderSubtle)
                    DatePicker("Reminder time", selection: Binding(get: {
                        Calendar.current.date(bySettingHour: store.data.preferences.reminderHour, minute: store.data.preferences.reminderMinute, second: 0, of: Date()) ?? Date()
                    }, set: { date in
                        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                        store.update { $0.preferences.reminderHour = parts.hour ?? 18; $0.preferences.reminderMinute = parts.minute ?? 0 }
                    }), displayedComponents: .hourAndMinute)
                    Divider().overlay(Theme.borderSubtle)
                    PreferenceSwitch(title: "End of a rest timer", key: \.restReminder)
                    Divider().overlay(Theme.borderSubtle)
                    PreferenceSwitch(title: "Recovery check-ins", key: \.recoveryReminder)
                    Divider().overlay(Theme.borderSubtle)
                    PreferenceSwitch(title: "Training milestones", key: \.milestoneReminder)
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .padding(16)
                .glassCard(cornerRadius: 20)

                #if WORKOUT_LIVE
                VStack(spacing: 12) {
                    PreferenceSwitch(title: "Show active workout on Lock Screen", key: \.liveWorkout)
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .padding(16)
                .glassCard(cornerRadius: 20)
                #endif

                Text("Each upcoming session gets one reminder. A rest timer follows the last set you confirmed.")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 4)
            }
            .padding(18)
        }
        .darkScreenBackground()
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task { await checkPermission() }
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
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    do { document = BackupFile(data: try Archive.encode(store.data)); export = true }
                    catch { store.issue = error.localizedDescription }
                } label: {
                    settingsNavCard(icon: "square.and.arrow.up", title: "Export backup to Files", subtitle: "Save a private JSON snapshot of your journal")
                }
                .buttonStyle(.plain)

                Button { importing = true } label: {
                    settingsNavCard(icon: "square.and.arrow.down", title: "Import a backup", subtitle: "Restore workouts, nutrition, and plans from JSON")
                }
                .buttonStyle(.plain)

                Button { undo = true } label: {
                    settingsNavCard(icon: "arrow.uturn.backward", title: "Recover previous restore point", subtitle: "Roll back to the journal saved before your last restore")
                }
                .buttonStyle(.plain)

                Text("A backup includes workouts, meals, health readings and routes. Choose a private location in Files. Account & Coach credentials stay in Keychain.")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 4)
            }
            .padding(18)
        }
        .darkScreenBackground()
        .navigationTitle("Backups")
        .navigationBarTitleDisplayMode(.inline)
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
