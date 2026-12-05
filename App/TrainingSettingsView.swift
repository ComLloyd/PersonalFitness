import SwiftUI
import FitnessCore

struct TrainingSettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var newLocation = ""
    private var profile: TrainingProfile { store.data.training.profile }

    private func change(_ edit: (inout TrainingProfile) -> Void) {
        store.update { state in
            edit(&state.training.profile)
            state.refreshPlan(now: Date())
        }
    }

    private func binding<T>(_ key: WritableKeyPath<TrainingProfile, T>) -> Binding<T> {
        Binding(get: { profile[keyPath: key] }, set: { value in change { $0[keyPath: key] = value } })
    }

    private func membership<T: Hashable>(_ key: WritableKeyPath<TrainingProfile, Set<T>>, _ value: T) -> Binding<Bool> {
        Binding(get: { profile[keyPath: key].contains(value) }, set: { on in
            change { p in
                if on { p[keyPath: key].insert(value) } else { p[keyPath: key].remove(value) }
            }
        })
    }

    var body: some View {
        Form {
            Section {
                ForEach(TrainingGoal.allCases, id: \.self) { goal in
                    Picker(goal.rawValue, selection: Binding(get: { profile.goals[goal] ?? 0 }, set: { weight in
                        change { p in
                            if weight == 0 { p.goals.removeValue(forKey: goal) }
                            else { p.goals[goal] = weight }
                        }
                    })) {
                        Text("Off").tag(0)
                        Text("Low").tag(1)
                        Text("Medium").tag(2)
                        Text("High").tag(3)
                    }
                }
            } header: { Text("Goals") } footer: { Text("Higher priorities receive more sessions. With every goal off, the planner uses general fitness.") }

            Section("Experience and time") {
                Picker("Training split", selection: binding(\.split)) {
                    ForEach(TrainingSplit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Training experience", selection: binding(\.experience)) {
                    ForEach(TrainingExperience.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Stepper("Up to \(profile.maxMinutes) min per session", value: binding(\.maxMinutes), in: 5...120, step: 5)
                NavigationLink("Available days & per-day rules") {
                    List {
                        Section {
                            ForEach(1...7, id: \.self) { n in
                                Toggle(Calendar.current.weekdaySymbols[n - 1], isOn: membership(\.weekdays, n))
                            }
                        } header: { Text("Training days") }
                        Section {
                            ForEach(1...7, id: \.self) { n in
                                if profile.weekdays.contains(n) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(Calendar.current.weekdaySymbols[n - 1])
                                            .font(.subheadline.weight(.semibold))
                                        Stepper(
                                            "Max \(profile.minutes(forWeekday: n)) min",
                                            value: Binding(
                                                get: { profile.minutes(forWeekday: n) },
                                                set: { mins in change { $0.dayMaxMinutes[n] = mins } }
                                            ),
                                            in: 10...120,
                                            step: 5
                                        )
                                        Picker("Location", selection: Binding(
                                            get: { profile.dayLocationIDs[n] ?? profile.locationID },
                                            set: { loc in change { $0.dayLocationIDs[n] = loc } }
                                        )) {
                                            ForEach(profile.locations) { loc in
                                                Text(loc.name).tag(loc.id)
                                            }
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        } header: { Text("Per-day duration & location") } footer: {
                            Text("Customize shorter weekday sessions, longer weekend sessions, or different equipment per day (e.g. Home on Monday, Full Gym on Saturday).")
                        }
                    }
                    .darkListStyle()
                    .navigationTitle("Schedule rules")
                }
            }

            Section("Equipment") {
                Picker("Training location", selection: binding(\.locationID)) {
                    ForEach(profile.locations) { location in Text(location.name).tag(location.id) }
                }
                NavigationLink("Edit equipment profiles") {
                    Form {
                        ForEach(profile.locations) { location in
                            Section(location.name) {
                                ForEach(TrainingGear.allCases, id: \.self) { gear in
                                    Toggle(gear.rawValue, isOn: Binding(get: {
                                        profile.locations.first { $0.id == location.id }?.equipment.contains(gear) == true
                                    }, set: { enabled in
                                        change { p in
                                            guard let i = p.locations.firstIndex(where: { $0.id == location.id }) else { return }
                                            if enabled { p.locations[i].equipment.insert(gear) } else { p.locations[i].equipment.remove(gear) }
                                        }
                                    }))
                                }
                            }
                        }
                        Section("New location") {
                            TextField("Location name", text: $newLocation)
                            Button("Add profile") {
                                let location = TrainingLocation(name: newLocation.trimmingCharacters(in: .whitespacesAndNewlines))
                                change { $0.locations.append(location); $0.locationID = location.id }
                                newLocation = ""
                            }.disabled(newLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }.navigationTitle("Equipment profiles")
                }
            }
            Section("Preferences and limitations") {
                NavigationLink("Movements to avoid") {
                    List {
                        Section {
                            ForEach(TrainingMovement.allCases, id: \.self) { m in
                                Toggle(m.rawValue, isOn: membership(\.restricted, m))
                            }
                        } footer: { Text("Selected movements are excluded from the planner, manual workouts and swaps. For a specific exercise, use the exercise library.") }
                    }.navigationTitle("Movements to avoid")
                }
                NavigationLink("Exercise preferences") { TrainingLibraryView() }
            }
            Section {
                Toggle("Record comfortable squat repetitions", isOn: Binding(get: { profile.baselineSquats != nil }, set: { on in
                    change { $0.baselineSquats = on ? 5 : nil }
                }))
                if let reps = profile.baselineSquats {
                    Stepper("\(reps) repetitions", value: Binding(get: { profile.baselineSquats ?? 5 }, set: { n in change { $0.baselineSquats = n } }), in: 1...50)
                }
                Toggle("Record comfortable walking duration", isOn: Binding(get: { profile.comfortableWalkMinutes != nil }, set: { on in
                    change { $0.comfortableWalkMinutes = on ? 5 : nil }
                }))
                if let minutes = profile.comfortableWalkMinutes {
                    Stepper("\(minutes) minutes", value: Binding(get: { profile.comfortableWalkMinutes ?? 5 }, set: { n in change { $0.comfortableWalkMinutes = n } }), in: 1...120)
                }
            } header: { Text("Optional starting points") } footer: {
                Text("Use a recent, comfortable effort. Stop well before fatigue. You can skip either measure.")
            }
        }
        .darkListStyle()
        .navigationTitle("Training preferences")
    }
}

