import SwiftUI
import UniformTypeIdentifiers
import CoreMotion
import FitnessCore

struct ActivityHealthView: View {
    @EnvironmentObject var store: AppStore
    @State private var picker = false
    @State private var busy = false
    @State private var message: String?
    @State private var pedometer = CMPedometer()
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("TODAY'S MEASUREMENTS")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mint)
                        Spacer()
                        NavigationLink { ActivityCheckIn(date: .now) } label: {
                            Text("Edit check-in")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Theme.mint))
                        }
                        .buttonStyle(.plain)
                    }
                    ActivityHealthRows(day: store.data.activity.health(on: .now))
                }
                .padding(16)
                .glassCard(cornerRadius: 20, highlighted: true)

                VStack(alignment: .leading, spacing: 10) {
                    Text("HEALTH SOURCES")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)

                    #if HEALTHKIT
                    Button {
                        Task { @MainActor in
                            busy = true
                            defer { busy = false }
                            do {
                                let imported = try await ActivityHealthKit.sync()
                                UserDefaults.standard.set(true, forKey: "personalFitness.healthKitAuthorized")
                                accept(imported)
                            }
                            catch { message = error.localizedDescription }
                        }
                    } label: {
                        healthSourceRow(icon: "applewatch.radiowaves.left.and.right", title: "Sync Apple Watch & Apple Health", subtitle: "Read Watch sleep stages, heart rate, HRV, steps & workouts")
                    }
                    .buttonStyle(.plain)
                    #else
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Apple Watch Live HealthKit", systemImage: "applewatch")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                        Text("You're running the free-SideStore Core build. Apple blocks live HealthKit on free Apple IDs. To bring in Apple Watch sleep & heart rate here, tap Import Apple Health XML below (or install PersonalFitness-Enhanced.ipa with a HealthKit-enabled signing profile).")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
                    #endif

                    if CMPedometer.isStepCountingAvailable() {
                        Button { readSteps() } label: {
                            healthSourceRow(icon: "shoeprints.fill", title: "Read today’s iPhone steps", subtitle: "Uses on-device CoreMotion pedometer")
                        }
                        .buttonStyle(.plain)
                    }

                    Button { picker = true } label: {
                        healthSourceRow(icon: "square.and.arrow.down.fill", title: "Import Apple Health XML", subtitle: "Process export.xml offline on this iPhone")
                    }
                    .buttonStyle(.plain)

                    Text("In Health, tap your profile picture → Export All Health Data, unzip in Files, and select export.xml. Manual daily entries take priority over imported data.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.top, 2)
                }
                .disabled(busy)
                .padding(16)
                .glassCard(cornerRadius: 20)

                if busy {
                    HStack(spacing: 10) {
                        ProgressView().tint(Theme.mint)
                        Text("Reading measurements…")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 16)
                }

                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.mint)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 16)
                }

                NavigationLink { ActivityZones() } label: {
                    healthSourceRow(icon: "waveform.path.ecg", title: "Heart rate zone boundaries", subtitle: store.data.activity.zoneBoundaries == nil ? "Not configured" : "Custom 5-zone thresholds active")
                        .padding(14)
                        .glassCard(cornerRadius: 18)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Health & check-ins")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $picker, allowedContentTypes: [.xml], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                busy = true
                Task { @MainActor in
                    defer { busy = false }
                    do {
                        let imported = try await Task.detached(priority: .userInitiated) {
                            let access = url.startAccessingSecurityScopedResource()
                            defer { if access { url.stopAccessingSecurityScopedResource() } }
                            return try ActivityHealthXML.read(url: url)
                        }.value
                        accept(imported)
                    } catch { message = error.localizedDescription }
                }
            } catch { message = error.localizedDescription }
        }
    }
    private func healthSourceRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            WorkoutIconTile(symbol: icon, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
        }
        .padding(.vertical, 4)
    }

    @MainActor private func accept(_ imported: ActivityImport) {
        var count = 0
        if store.update({ data in
            let training = data.training
            count = imported.apply(to: &data.activity, training: training)
        }) {
            message = "Read \(imported.days.count) days of measurements. Added \(count) activities."
        }
    }
    private func readSteps() {
        busy = true
        let now = Date()
        pedometer.queryPedometerData(from: Calendar.current.startOfDay(for: now), to: now) { sample, error in
            DispatchQueue.main.async {
                busy = false
                if let steps = sample?.numberOfSteps.intValue {
                    var day = HealthDay(now, source: .motion)
                    day.steps = steps
                    if store.update({ $0.activity.saveHealth(day) }) { message = "\(steps.formatted()) iPhone steps read." }
                } else { message = error?.localizedDescription ?? "No step total was available." }
            }
        }
    }
}

struct ActivityHealthRows: View {
    let day: HealthDay
    var body: some View {
        if !day.hasValues { Text("No measurements logged.").foregroundStyle(.secondary) }
        if let energy = day.energy { LabeledContent("Energy", value: "\(energy) / 5") }
        if let value = day.sleepHours { LabeledContent("Sleep", value: "\(value.formatted(.number.precision(.fractionLength(1)))) hr") }
        if let value = day.steps { LabeledContent("Steps", value: value.formatted()) }
        if let value = day.restingPulse { LabeledContent("Resting heart rate", value: "\(Int(value.rounded())) bpm") }
        if let value = day.meanPulse { LabeledContent("Average measured heart rate", value: "\(Int(value.rounded())) bpm") }
        if let value = day.variabilityMS { LabeledContent("Heart rate variability", value: "\(Int(value.rounded())) ms") }
    }
}

struct ActivityCheckIn: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let date: Date
    @State private var energy: Int?
    @State private var sleep = ""
    @State private var steps = ""
    @State private var pulse = ""
    @State private var variability = ""
    @State private var error = ""
    @State private var loaded = false
    var body: some View {
        Form {
            Section(date.formatted(date: .long, time: .omitted)) {
                Picker("Energy", selection: $energy) {
                    Text("Unreported").tag(nil as Int?)
                    ForEach(1...5, id: \.self) { n in Text("\(n) · \(["Very low", "Low", "Usual", "Good", "High"][n-1])").tag(n as Int?) }
                }
            }
            Section("Optional measurements") {
                numberRow("Sleep (hours)", $sleep)
                numberRow("Steps", $steps)
                numberRow("Resting pulse (bpm)", $pulse)
                numberRow("Heart rate variability (ms)", $variability)
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Button("Save check-in") { save() }
        }.darkListStyle().navigationTitle("Daily check-in").onAppear {
            guard !loaded else { return }
            loaded = true
            if let day = store.data.activity.days.first(where: { $0.source == .manual && Calendar.current.isDate($0.date, inSameDayAs: date) }) {
                energy = day.energy
                sleep = day.sleepHours.map { String($0) } ?? ""
                pulse = day.restingPulse.map { String($0) } ?? ""
                variability = day.variabilityMS.map { String($0) } ?? ""
                steps = day.steps.map { String($0) } ?? ""
            }
        }
    }
    private func numberRow(_ title: String, _ value: Binding<String>) -> some View {
        LabeledContent(title) { TextField("Optional", text: value).multilineTextAlignment(.trailing).keyboardType(.decimalPad).accessibilityLabel(title) }
    }
    private func save() {
        func number(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }
        func valid(_ s: String, _ range: ClosedRange<Double>) -> Bool { s.isEmpty || (number(s).map { range.contains($0) } ?? false) }
        guard valid(sleep, 0...24), valid(pulse, 1...350), valid(variability, 0...5000),
              steps.isEmpty || (Int(steps).map { (0...1_000_000).contains($0) } ?? false) else {
            error = "Check your numbers and units. Steps must be a whole number and sleep must be between 0 and 24 hours."
            return
        }
        var day = HealthDay(date)
        day.energy = energy
        day.sleepHours = number(sleep)
        day.steps = Int(steps)
        day.restingPulse = number(pulse)
        day.variabilityMS = number(variability)
        if store.update({ $0.activity.saveHealth(day) }) { dismiss() }
    }
}

private struct ActivityZones: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var cut = ["", "", "", ""]
    @State private var error = ""
    var body: some View {
        Form {
            Section {
                ForEach(0..<4, id: \.self) { i in
                    LabeledContent("Zone \(i + 2) starts at") { TextField("bpm", text: $cut[i]).keyboardType(.numberPad).multilineTextAlignment(.trailing).accessibilityLabel("Zone \(i+2) lower boundary in beats per minute") }
                }
            } footer: { Text("Use your own four ascending boundaries in beats per minute. Recorded heart samples are grouped into five zones. Leave all four blank to turn zones off.") }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Button("Save boundaries") {
                let values = cut.compactMap(Int.init)
                let empty = cut.allSatisfy(\.isEmpty)
                guard empty || (values.count == 4 && Set(values).count == 4 && values == values.sorted() && values.allSatisfy { (1...350).contains($0) }) else {
                    error = "Enter four increasing whole numbers or clear all fields."
                    return
                }
                if store.update({ $0.activity.zoneBoundaries = empty ? nil : values }) { dismiss() }
            }
        }.darkListStyle().navigationTitle("Heart rate zones").navigationBarTitleDisplayMode(.inline).onAppear { if let boundaries = store.data.activity.zoneBoundaries, boundaries.count == 4 { cut = boundaries.map(String.init) } }
    }
}
