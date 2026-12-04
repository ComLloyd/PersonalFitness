import SwiftUI
import FitnessCore

struct TrainingView: View {
    @EnvironmentObject var store: AppStore
    @State private var manual = false
    var body: some View {
        let training = store.data.training
        Group {
            if let active = training.active {
                TrainingLiveView(workout: active)
            } else {
                List {
                    Section("Next seven days") {
                        if training.plan.isEmpty {
                            Text(training.profile.weekdays.isEmpty ? "Choose your available days to generate a plan." :
                                "No upcoming sessions match your current schedule and exercise preferences.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(training.plan) { day in
                            NavigationLink { TrainingPlanView(day: day) } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                                        .font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                                    Text(day.title).font(.headline)
                                    Text("\(day.minutes) min · \(day.items.count) exercises").font(.subheadline).foregroundStyle(.secondary)
                                }.padding(.vertical, 4)
                            }
                        }
                    }
                    Section {
                        Button { manual = true } label: { Label("Build a workout", systemImage: "plus.circle.fill") }
                        NavigationLink { TrainingLibraryView() } label: { Label("Exercise library", systemImage: "books.vertical") }
                        NavigationLink { TrainingSettingsView() } label: { Label("Training preferences", systemImage: "slider.horizontal.3") }
                    }
                    if !training.history.isEmpty {
                        Section("Completed workouts") {
                            ForEach(training.history.sorted { $0.startedAt > $1.startedAt }) { session in
                                NavigationLink { TrainingRecap(session: session) } label: {
                                    VStack(alignment: .leading) {
                                        Text(session.title)
                                        Text(session.startedAt, format: .dateTime.weekday().month().day()).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Train")
                .sheet(isPresented: $manual) { NavigationStack { TrainingManualView() } }
            }
        }
    }
}

struct TrainingPlanView: View {
    @EnvironmentObject var store: AppStore
    let day: TrainingPlanDay
    var body: some View {
        let state = store.data.training
        if let active = state.active, active.planDate == day.date {
            TrainingLiveView(workout: active)
        } else if let current = state.plan.first(where: { $0.date == day.date }) {
            List {
                Section {
                    LabeledContent("Scheduled", value: current.date.formatted(.dateTime.weekday().month().day()))
                    LabeledContent("Estimated time", value: "\(current.minutes) min")
                    Text(current.reason).font(.callout).foregroundStyle(.secondary)
                }
                Section("Planned work") {
                    ForEach(current.items) { item in
                        if let e = state.exercise(id: item.exerciseID) {
                            VStack(alignment: .leading, spacing: 6) {
                                NavigationLink { TrainingExerciseView(exercise: e) } label: { Text(e.name).font(.headline) }
                                Text(TrainingFormat.target(item, metric: store.data.preferences.metric))
                                Text(item.note).font(.caption).foregroundStyle(.secondary)
                                let alternatives = state.substitutions(for: e.id).filter { next in !current.items.contains { $0.exerciseID == next.id } }
                                if !alternatives.isEmpty {
                                    Menu("Swap exercise") {
                                        ForEach(alternatives) { alt in
                                            Button(alt.name) {
                                                store.update { _ = $0.training.substitute(planDate: current.date, exerciseID: e.id, with: alt.id) }
                                            }
                                        }
                                    }.font(.caption).buttonStyle(.borderless)
                                }
                            }.padding(.vertical, 4)
                        }
                    }
                }
                if Calendar.current.isDateInToday(current.date), state.active == nil {
                    Button("Start workout", systemImage: "play.fill") {
                        store.update { _ = $0.training.startPlanned(on: current.date) }
                    }
                }
            }.navigationTitle(current.title)
        } else if let session = state.history.last(where: { $0.planDate == day.date }) {
            TrainingRecap(session: session)
        } else {
            ContentUnavailableView("Plan updated", systemImage: "calendar", description: Text("Open your current schedule in Train."))
        }
    }
}

struct TrainingRecap: View {
    @EnvironmentObject var store: AppStore
    let session: TrainingSession
    var body: some View {
        let ids = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
        List {
            Section {
                LabeledContent("Started", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Active duration", value: TrainingFormat.duration(Int(session.durationSeconds)))
                LabeledContent("Confirmed sets", value: String(session.sets.count))
            }
            ForEach(ids, id: \.self) { id in
                Section(store.data.training.exercise(id: id)?.name ?? id) {
                    ForEach(session.sets.filter { $0.exerciseID == id }) { set in
                        VStack(alignment: .leading) {
                            Text(TrainingFormat.result(set, metric: store.data.preferences.metric))
                            if store.data.training.isRecord(set) { Label("Personal record", systemImage: "medal").font(.caption).foregroundStyle(Color.accentColor) }
                        }
                    }
                }
            }
        }.navigationTitle(session.title)
    }
}

private struct TrainingManualView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var selected: [String] = []
    @State private var title = ""
    @State private var search = ""
    var body: some View {
        let state = store.data.training
        let options = state.exercises.filter {
            state.eligible($0) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
        }.sorted { $0.name < $1.name }
        List {
            TextField("Workout name", text: $title)
            if !selected.isEmpty {
                Section("Workout order") {
                    ForEach(selected, id: \.self) { id in Text(state.exercise(id: id)?.name ?? id) }
                        .onMove { selected.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { selected.remove(atOffsets: $0) }
                }
            }
            Section("Available exercises") {
                if options.isEmpty { Text("No matching exercises for this location and experience level.").foregroundStyle(.secondary) }
                ForEach(options) { e in
                    Button {
                        if let index = selected.firstIndex(of: e.id) { selected.remove(at: index) }
                        else { selected.append(e.id) }
                    } label: {
                        HStack { Text(e.name); Spacer(); Image(systemName: selected.contains(e.id) ? "checkmark.circle.fill" : "circle") }
                    }
                }
            }
        }
        .navigationTitle("Build a workout")
        .searchable(text: $search)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Start") {
                    var accepted = false
                    if store.update({ accepted = $0.training.startManual(ids: selected, title: title) }), accepted { dismiss() }
                }.disabled(selected.isEmpty)
            }
            ToolbarItem(placement: .bottomBar) { EditButton() }
        }
    }
}
