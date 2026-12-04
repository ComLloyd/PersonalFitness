import SwiftUI

struct CoachView: View {
    @EnvironmentObject var store: AppStore
    private struct Turn: Identifiable {
        var id = UUID()
        var question: String, answer: CoachReply, source: String
    }
    @State private var turns: [Turn] = []
    @State private var draft = ""
    @State private var busy = false
    @State private var consent = false
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                List {
                    if turns.isEmpty {
                        Section("Ask about your journal") {
                            ForEach(["Explain my next workout","How is my recovery?","Shorten my next session","Suggest an exercise swap"], id: \.self) { q in
                                Button(q) { Task { await ask(q) } }.disabled(busy)
                            }
                        }
                    }
                    ForEach(turns) { turn in
                        Section {
                            Text(turn.question).font(.headline)
                            Text(turn.answer.text).textSelection(.enabled)
                            if let edit = turn.answer.edit {
                                Button("Apply to my plan") {
                                    var applied = false
                                    let saved = store.update { applied = edit.apply(to: &$0.training) }
                                    if let i = turns.firstIndex(where: { $0.id == turn.id }) {
                                        turns[i].answer = .init(text: saved && applied ? "Your training plan has been updated." : "The session changed. Ask again to review the current plan.")
                                    }
                                }
                            }
                        } footer: { Text(turn.source) }.id(turn.id)
                    }
                    if busy { ProgressView("Consulting coach") }
                }.onChange(of: turns.count) { _,_ in if let id = turns.last?.id { reader.scrollTo(id,anchor:.bottom) } }
            }
            HStack(alignment: .bottom) {
                let emptyDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                TextField("Ask your coach", text: $draft, axis: .vertical).lineLimit(1...4).textFieldStyle(.roundedBorder)
                Button { Task { await ask(draft) } } label: { Image(systemName:"arrow.up.circle.fill").font(.title2) }
                    .accessibilityLabel("Send on this device")
                    .disabled(emptyDraft)
                if CoachKey.read() != nil {
                    Button { consent = true } label: { Image(systemName:"cloud") }
                        .accessibilityLabel("Ask free cloud provider")
                        .disabled(emptyDraft)
                }
            }.disabled(busy).padding()
        }.navigationTitle("Coach").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Send this question to OpenRouter?", isPresented: $consent) {
            Button("Send question") { Task { await ask(draft, cloud:true) } }
        } message: { Text("Only this text is sent. Remove any personal details before sending.\n\n\(draft)") }
    }
    @MainActor private func ask(_ input: String, cloud: Bool = false) async {
        let question = String(input.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1200))
        guard !busy, !question.isEmpty else { return }
        busy = true
        draft = ""
        defer { busy = false }
        var topic = CoachTopic.local(question, training:store.data.training)
        var source = "Offline coach"
        if topic != .medical {
            if cloud, let key = CoachKey.read() {
                do { topic = try await CloudCoach.shared.topic(for: question, key:key); source = "OpenRouter · journal answer generated locally" }
                catch { source = "Offline coach · \(error.localizedDescription)" }
            } else if store.data.preferences.deviceCoach, let intent = await CoachModels.device(question), intent != .help {
                topic = intent
                source = "Apple Intelligence · local journal"
            }
        }
        turns.append(.init(question:question,answer:CoachEngine.reply(topic, question:question, data:store.data),source:source))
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
                PreferenceSwitch(title:"Use Apple Intelligence when available",key:\.deviceCoach)
                LabeledContent("On-device model",value:CoachModels.available ? "Ready" : "Unavailable")
            } footer: { Text("The offline coach reads your actual journal and validates each plan change. Apple Intelligence helps interpret questions on supported devices.") }
            Section("Optional cloud coach") {
                if configured {
                    Button("Remove OpenRouter key",role:.destructive) { save("") }
                } else {
                    SecureField("OpenRouter API key",text:$key).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle("I’m 18 or older and eligible to use OpenRouter",isOn:$adult)
                    Button("Save key in Keychain") { save(key.trimmingCharacters(in:.whitespacesAndNewlines)) }.disabled(!adult || key.isEmpty)
                }
                Link("Provider terms",destination:URL(string:"https://openrouter.ai/terms")!)
                Text("The cloud button asks before sending each question. It uses the free model router, a zero-price ceiling and a limit of five requests per day.").font(.footnote)
            }
        }.navigationTitle("Coach and privacy").onAppear { configured = CoachKey.read() != nil }
    }
    private func save(_ value: String) {
        do { try CoachKey.save(value); configured = !value.isEmpty; key = "" }
        catch { store.issue = error.localizedDescription }
    }
}

struct CoachInsightView: View {
    @EnvironmentObject var store: AppStore
    @State private var insight: String?
    var body: some View {
        Group { if let insight { Section("Coach insight") { Text(insight) } } }
            .task(id: store.data.training.history.last?.id) {
                guard store.data.preferences.deviceCoach, CoachModels.available, !store.data.training.history.isEmpty else { insight = nil; return }
                let context = store.data.activity.trainingContext(on: Date(), training: store.data.training)
                let prompt = "Pick the most relevant topic from readiness, progress, or plan. Readiness fraction: \(String(describing: context.readiness)). Completed sessions: \(store.data.training.history.count). Upcoming sessions: \(store.data.training.plan.count)."
                if let topic = await CoachModels.device(prompt), [.plan,.progress,.readiness].contains(topic) {
                    insight = CoachEngine.reply(topic,question:"",data:store.data).text
                }
            }
    }
}
