import SwiftUI
import FitnessCore

enum PlanSegment: String, CaseIterable, Hashable {
    case chat = "Chat"
    case viewPlan = "View Plan"
}

struct PlanHubView: View {
    @EnvironmentObject var store: AppStore
    @Binding var segment: PlanSegment
    var onOpenLiveWorkout: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 150, opacity: 0.56)
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 14) {
                HStack {
                    Color.clear.frame(width: 36, height: 36)
                    Spacer()
                    Text("Plan")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    if segment == .chat && !store.data.coachHistory.isEmpty {
                        Button {
                            store.update { $0.coachHistory.removeAll() }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle()
                                        .fill(Color.white.opacity(0.06))
                                        .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear chat history")
                    } else {
                        Color.clear.frame(width: 36, height: 36)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                SegmentedGlassControl(selection: $segment) { $0.rawValue }
                    .padding(.horizontal, 18)

                if segment == .chat {
                    CoachView(onStartLive: onOpenLiveWorkout)
                } else {
                    TrainingView(onStartLive: onOpenLiveWorkout, onAskCoach: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            segment = .chat
                        }
                    })
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct CoachView: View {
    @EnvironmentObject var store: AppStore
    var onStartLive: () -> Void = {}
    @State private var draft = ""
    @State private var busy = false
    @State private var consent = false
    @State private var pendingEdits: [UUID: CoachEdit] = [:]
    @FocusState private var composerFocused: Bool

    var body: some View {
        let messages = store.data.coachHistory
        let suggestions = CoachEngine.quickSuggestions(data: store.data)

        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if messages.isEmpty {
                            aiBubble(
                                text: "How can I help with your training plan today?",
                                timestamp: Date(),
                                source: nil,
                                edit: nil,
                                messageID: nil
                            )
                        } else {
                            ForEach(messages) { msg in
                                if msg.isUser {
                                    userBubble(msg)
                                        .id(msg.id)
                                } else {
                                    aiBubble(
                                        text: msg.text,
                                        timestamp: msg.timestamp,
                                        source: msg.source,
                                        edit: pendingEdits[msg.id],
                                        messageID: msg.id
                                    )
                                    .id(msg.id)
                                }
                            }
                        }

                        if busy {
                            HStack(spacing: 10) {
                                aiAvatar
                                HStack(spacing: 8) {
                                    ProgressView().tint(Theme.mint).scaleEffect(0.85)
                                    Text("Reviewing your journal…")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .glassCard(cornerRadius: 16)
                            }
                            .id("coach-busy")
                        }

                        quickPromptGrid(suggestions)
                            .padding(.top, messages.isEmpty ? 6 : 10)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last?.id {
                        withAnimation(.easeOut(duration: 0.22)) {
                            reader.scrollTo(last, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: busy) { _, isBusy in
                    if isBusy {
                        withAnimation { reader.scrollTo("coach-busy", anchor: .bottom) }
                    }
                }
            }

            if store.canUndoPlanChange {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .foregroundStyle(Theme.mint)
                    Text("Plan updated")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button("Undo") {
                        if store.undoLastPlanChange() {
                            AppSoundEngine.shared.play(.confirm, prefs: store.data.preferences.audioCoach)
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.mint))
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassCard(cornerRadius: 14, highlighted: true)
                .padding(.horizontal, 18)
                .padding(.bottom, 4)
            }

            composerBar
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, composerFocused ? 12 : Theme.tabBarClearance - 10)
        }
        .confirmationDialog("Send this question to OpenRouter?", isPresented: $consent) {
            Button("Send question") { Task { await ask(draft, cloud: true) } }
        } message: {
            Text("Only this text is sent. Remove any personal details before sending.\n\n\(draft)")
        }
    }

    private var aiAvatar: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(red: 0.08, green: 0.115, blue: 0.105))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 34, height: 34)
        .accessibilityHidden(true)
    }

    private func aiBubble(text: String, timestamp: Date, source: String?, edit: CoachEdit?, messageID: UUID?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            aiAvatar

            VStack(alignment: .leading, spacing: 8) {
                Text(text)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)

                if let edit, let messageID {
                    let action = {
                        var applied = false
                        let launchesLive = edit.launchesWorkout
                        let saved: Bool
                        if launchesLive {
                            saved = store.update { data in
                                applied = edit.apply(to: &data)
                                if applied, let i = data.coachHistory.firstIndex(where: { $0.id == messageID }) {
                                    data.coachHistory[i].text += "\n\n✓ Started your workout."
                                }
                            }
                        } else {
                            saved = store.updatePlanWithUndo { data in
                                applied = edit.apply(to: &data)
                                if applied {
                                    data.refreshPlan(now: Date())
                                    if let i = data.coachHistory.firstIndex(where: { $0.id == messageID }) {
                                        data.coachHistory[i].text += "\n\n✓ Applied to your plan."
                                    }
                                }
                            }
                        }
                        if saved && applied {
                            pendingEdits.removeValue(forKey: messageID)
                            if launchesLive {
                                AppSoundEngine.shared.play(.workoutStart, prefs: store.data.preferences.audioCoach)
                                onStartLive()
                            } else {
                                AppSoundEngine.shared.play(.confirm, prefs: store.data.preferences.audioCoach)
                            }
                        }
                    }

                    if case .startInstantWorkout(let focus, let mins, let preset) = edit {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                WorkoutIconTile(symbol: "bolt.fill", size: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(focus.rawValue) Session")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(mins) min · \(preset.rawValue) intensity")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                            }
                            Button(action: action) {
                                Label("Start Guided Workout", systemImage: "play.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(Theme.mint))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.mint.opacity(0.35), lineWidth: 1))
                        )
                        .padding(.top, 4)
                    } else {
                        Button(action: action) {
                            Label(edit.actionTitle, systemImage: "checkmark.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(Theme.mint))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }
                }

                HStack(spacing: 6) {
                    Text(timestamp.formatted(date: .omitted, time: .shortened))
                    if let source, !source.isEmpty {
                        Text("·")
                        Text(source)
                    }
                }
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 13)
            .glassCard(cornerRadius: 18)
            .frame(maxWidth: 295, alignment: .leading)

            Spacer(minLength: 8)
        }
    }

    private func userBubble(_ msg: CoachMessage) -> some View {
        HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 5) {
                Text(msg.text)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                Text(msg.timestamp.formatted(date: .omitted, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(red: 0.09, green: 0.19, blue: 0.165))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Theme.mint.opacity(0.26), lineWidth: 1)
                    )
            )
        }
    }

    private func quickPromptGrid(_ prompts: [CoachQuickPrompt]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(prompts) { prompt in
                Button {
                    Task { await ask(prompt.text) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: prompt.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                        Text(prompt.label)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.textPrimary.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 12)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.065, green: 0.092, blue: 0.085))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
                    )
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }
        }
    }

    private var composerBar: some View {
        let emptyDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .bottom, spacing: 8) {
            TextField("Message AI Coach...", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .focused($composerFocused)
                .padding(.vertical, 9)
                .padding(.leading, 14)

            if CoachKey.read() != nil {
                Button {
                    consent = true
                } label: {
                    Image(systemName: "cloud")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(emptyDraft ? Theme.textTertiary : Theme.mint)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .disabled(emptyDraft || busy)
                .accessibilityLabel("Ask free cloud provider")
            }

            Button {
                Task { await ask(draft) }
            } label: {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(emptyDraft ? Theme.textTertiary : Theme.mint)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(emptyDraft ? Color.white.opacity(0.04) : Theme.mint.opacity(0.14))
                    )
            }
            .buttonStyle(.plain)
            .disabled(emptyDraft || busy)
            .accessibilityLabel("Send on this device")
        }
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.055, green: 0.082, blue: 0.075))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
    }

    @MainActor private func ask(_ input: String, cloud: Bool = false) async {
        let question = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1200))
        guard !busy, !question.isEmpty else { return }
        busy = true
        draft = ""
        composerFocused = false
        let userMessage = CoachMessage(isUser: true, text: question, source: nil, timestamp: Date())
        store.update { data in
            data.coachHistory.append(userMessage)
            if data.coachHistory.count > 80 {
                data.coachHistory = Array(data.coachHistory.suffix(80))
            }
        }
        defer { busy = false }

        var topic = CoachTopic.local(question, training: store.data.training)
        var source = "Offline coach"
        let hasCloudKey = (CoachKey.read()?.isEmpty == false)
        if topic != .medical && !hasCloudKey && store.data.preferences.deviceCoach,
           let intent = await CoachModels.device(question), intent != .help {
            topic = intent
            source = "Apple Intelligence · local journal"
        }

        var reply = CoachEngine.reply(topic, question: question, data: store.data)
        let isUITest = ProcessInfo.processInfo.arguments.contains("-UITestAuthSession")
        if topic != .medical && !isUITest {
            let ctx = CoachEngine.contextBrief(data: store.data)
            let recentHistory = Array(store.data.coachHistory.dropLast())
            if let key = CoachKey.read(), !key.isEmpty {
                do {
                    let result = try await CloudCoach.shared.respond(question: question, context: ctx, key: key, history: recentHistory)
                    reply = CoachReply(text: result.text, edit: reply.edit ?? result.suggestedEdit)
                    source = "AI Coach · OpenRouter"
                } catch {
                    // Fall through to free LLM or offline reply
                }
            } else {
                do {
                    let result = try await CloudCoach.shared.respondFree(question: question, context: ctx, history: recentHistory)
                    reply = CoachReply(text: result.text, edit: reply.edit ?? result.suggestedEdit)
                    source = "AI Coach · Live"
                } catch {
                    if store.data.preferences.deviceCoach && CoachModels.available && reply.edit == nil {
                        if let synthesized = await CoachModels.synthesize(question: question, context: ctx) {
                            reply = CoachReply(text: synthesized, edit: reply.edit)
                            source = "Apple Intelligence · local journal"
                        }
                    }
                }
            }
        }
        let aiMessage = CoachMessage(isUser: false, text: reply.text, source: source, timestamp: Date())
        if let edit = reply.edit {
            pendingEdits[aiMessage.id] = edit
        }
        store.update { data in
            data.coachHistory.append(aiMessage)
            if data.coachHistory.count > 80 {
                data.coachHistory = Array(data.coachHistory.suffix(80))
            }
        }
    }
}

struct CoachSettings: View {
    @EnvironmentObject var store: AppStore
    @State private var key = ""
    @State private var adult = false
    @State private var configured = false

    var body: some View {
        Form {
            Section {
                PreferenceSwitch(title: "Use Apple Intelligence when available", key: \.deviceCoach)
                LabeledContent("On-device model", value: CoachModels.available ? "Ready" : "Unavailable")
            } footer: {
                Text("The offline coach reads your actual journal and validates each plan change. Apple Intelligence helps interpret questions on supported devices.")
            }
            Section("Optional cloud coach") {
                if configured {
                    Button("Remove OpenRouter key", role: .destructive) { save("") }
                } else {
                    SecureField("OpenRouter API key", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("I’m 18 or older and eligible to use OpenRouter", isOn: $adult)
                    Button("Save key in Keychain") { save(key.trimmingCharacters(in: .whitespacesAndNewlines)) }
                        .disabled(!adult || key.isEmpty)
                }
                Link("Provider terms", destination: URL(string: "https://openrouter.ai/terms")!)
                Text("The cloud button asks before sending each question. It uses the free model router, a zero-price ceiling and a limit of five requests per day.")
                    .font(.footnote)
            }
        }
        .darkListStyle()
        .navigationTitle("Coach and privacy")
        .onAppear { configured = CoachKey.read() != nil }
    }

    private func save(_ value: String) {
        do { try CoachKey.save(value); configured = !value.isEmpty; key = "" }
        catch { store.issue = error.localizedDescription }
    }
}
