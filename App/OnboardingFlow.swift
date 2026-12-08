import SwiftUI
import FitnessCore

/// Deterministic + optional Apple Intelligence interpreter that converts natural-language
/// onboarding goals into structured profile updates so follow-up steps adapt automatically.
enum OnboardingInterpreter {
    struct Insights: Equatable {
        var goals: [TrainingGoal: Int] = [:]
        var experience: TrainingExperience?
        var locationID: String?
        var maxMinutes: Int?
        var daysPerWeek: Int?
        var restrictions: Set<TrainingMovement> = []
        var tags: [String] = []
    }

    static func parse(_ raw: String) -> Insights {
        let q = raw.lowercased()
        var out = Insights()
        guard !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return out }

        func has(_ words: [String]) -> Bool { words.contains { q.contains($0) } }

        if has(["strength", "stronger", "lift", "power", "heavy"]) { out.goals[.strength] = 3; out.tags.append("Strength") }
        if has(["fat loss", "lose fat", "weight loss", "cut", "shred", "lean", "burn fat", "recomp"]) { out.goals[.fatLoss] = 3; out.tags.append("Fat Loss") }
        if has(["muscle", "hypertrophy", "tone", "build size", "bulk", "upper body"]) { out.goals[.muscle] = 3; out.tags.append("Muscle") }
        if has(["run", "5k", "10k", "jog", "marathon", "sprint"]) { out.goals[.running] = 3; out.tags.append("Running") }
        if has(["walk", "steps", "daily walk"]) { out.goals[.walking] = 2; out.tags.append("Walking") }
        if has(["cycl", "bike", "spin"]) { out.goals[.cycling] = 3; out.tags.append("Cycling") }
        if has(["cardio", "endurance", "stamina", "conditioning", "athletic"]) { out.goals[.endurance] = 2; out.tags.append("Conditioning") }
        if has(["mobil", "flexib", "stretch", "stiff", "posture"]) { out.goals[.mobility] = 2; out.tags.append("Mobility") }
        if has(["bodyweight", "calisthenic", "no equipment", "no gear"]) { out.goals[.bodyweight] = 3; out.tags.append("Bodyweight") }

        if has(["beginner", "new to", "starting out", "haven't worked out", "first time"]) {
            out.experience = .beginner; out.tags.append("Beginner")
        } else if has(["advanced", "years of", "experienced", "athlete"]) {
            out.experience = .advanced; out.tags.append("Experienced")
        } else if has(["intermediate", "regular", "few months", "already train"]) {
            out.experience = .intermediate; out.tags.append("Regular")
        }

        if has(["full gym", "commercial gym", "barbell", "cable", "gym membership"]) {
            out.locationID = "gym"; out.tags.append("Full Gym")
        } else if has(["dumbbell", "bench", "kettlebell", "weights at home"]) {
            out.locationID = "limited"; out.tags.append("Dumbbells / Bench")
        } else if has(["band", "at home", "home workout"]) && !has(["no equipment", "bodyweight only"]) {
            out.locationID = "home"; out.tags.append("Home")
        } else if has(["bodyweight", "no equipment", "no gear", "travel"]) {
            out.locationID = "bodyweight"; out.tags.append("Bodyweight")
        }

        if has(["knee", "patella"]) { out.restrictions.formUnion([.squat, .lunge]); out.tags.append("Knee-friendly") }
        if has(["shoulder", "rotator"]) { out.restrictions.insert(.overhead); out.tags.append("Shoulder-friendly") }
        if has(["lower back", "back pain", "lumbar"]) { out.restrictions.insert(.hinge); out.tags.append("Back-friendly") }

        // Parse explicit duration like "25 min" or "45 minutes"
        let words = q.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        for (i, w) in words.enumerated() {
            if let num = Int(w), i + 1 < words.count {
                let next = words[i + 1]
                if next.hasPrefix("min") && (10...120).contains(num) {
                    out.maxMinutes = num
                    out.tags.append("\(num) min")
                } else if next.hasPrefix("day") && (1...7).contains(num) {
                    out.daysPerWeek = num
                    out.tags.append("\(num)d / wk")
                }
            }
        }
        return out
    }

    static func suggestedWeekdays(count: Int) -> Set<Int> {
        switch max(1, min(7, count)) {
        case 1: return [2]
        case 2: return [2, 5]
        case 3: return [2, 4, 6]
        case 4: return [2, 3, 5, 6]
        case 5: return [2, 3, 4, 6, 7]
        case 6: return [2, 3, 4, 5, 6, 7]
        default: return Set(1...7)
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var isRevising: Bool = false
    var onFinished: (() -> Void)? = nil

    @State private var step: Int = 0
    @State private var nameText: String = ""
    @State private var goalPromptText: String = ""
    @State private var coachNote: String = ""
    @State private var refineText: String = ""
    @State private var refineReply: String = ""
    @State private var isThinking = false
    @State private var loaded = false

    private let totalSteps = 6
    private let calendar = Calendar.current

    private var parsedInsights: OnboardingInterpreter.Insights {
        OnboardingInterpreter.parse(goalPromptText)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 190, opacity: 0.52)
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 0) {
                topProgressBar

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        switch step {
                        case 0: introConversationStep
                        case 1: goalsStep
                        case 2: experienceAndJointsStep
                        case 3: scheduleAndEquipmentStep
                        case 4: fuelAndCoachingStep
                        default: programReviewStep
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }

                bottomNavigationBar
            }
        }
        .tint(Theme.mint)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            nameText = store.data.preferences.displayName
            goalPromptText = store.data.preferences.onboardingGoalNote
            step = isRevising ? 0 : min(totalSteps - 1, max(0, store.data.preferences.onboardingStep))
        }
        .onChange(of: step) { _, newStep in
            guard !isRevising else { return }
            store.update { $0.preferences.onboardingStep = newStep }
        }
    }

    // MARK: - Top Bar

    private var topProgressBar: some View {
        VStack(spacing: 10) {
            HStack {
                if isRevising {
                    Button("Cancel") { dismiss() }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                } else if step > 0 {
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { step = max(0, step - 1) }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous step")
                } else {
                    Color.clear.frame(width: 34, height: 34)
                }

                Spacer()

                Text("Step \(step + 1) of \(totalSteps)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)

                Spacer()

                if !isRevising && step < totalSteps - 1 {
                    Button("Skip") {
                        applyParsedInsightsIfNeeded()
                        store.update { $0.refreshPlan(now: Date()) }
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { step = totalSteps - 1 }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                } else {
                    Color.clear.frame(width: 34, height: 34)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.subtleFill)
                    Capsule()
                        .fill(Theme.mint)
                        .frame(width: geo.size.width * CGFloat(step + 1) / CGFloat(totalSteps))
                        .animation(.easeOut(duration: 0.25), value: step)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    // MARK: - Step 0: Conversational Personal Trainer Intro

    private var introConversationStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                Text(isRevising ? "REVISE YOUR PLAN" : "PERSONAL TRAINER")
                    .font(.caption.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(Theme.mint)
            }

            Text(isRevising ? "Let’s recalibrate your training." : "Let’s build a program around your life.")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Theme.textPrimary)

            Text("Tell me what you're aiming for in your own words — goals, equipment, schedule, or joints to protect. I'll tailor the next steps and skip anything you've already covered.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(3)

            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR NAME (OPTIONAL)")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                TextField("First name", text: $nameText)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Theme.subtleFill)
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("WHAT ARE YOU WORKING TOWARD?")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                TextField("e.g. Build strength and run a 5K, 4 days a week, 35 min with dumbbells at home…", text: $goalPromptText, axis: .vertical)
                    .lineLimit(3...6)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Theme.subtleFill)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    )
            }

            // Quick starter chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([
                        "Build strength & muscle at the gym, 4 days",
                        "Home dumbbells, 30 min, general fitness",
                        "Bodyweight only, mobility & core",
                        "Run faster + full-body strength, 3 days"
                    ], id: \.self) { example in
                        Button {
                            goalPromptText = example
                        } label: {
                            Text(example)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textPrimary.opacity(0.85))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !parsedInsights.tags.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Understood from your note", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(parsedInsights.tags, id: \.self) { tag in
                                Text(tag)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.onAccent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(Theme.mint))
                            }
                        }
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 16, highlighted: true)
            }
        }
    }

    // MARK: - Step 1: Visual Multi-Goal Priority

    private var goalsStep: some View {
        let profile = store.data.training.profile
        return VStack(alignment: .leading, spacing: 16) {
            Text("Prioritize your goals")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Tap any goal to set Primary, Secondary, or Off. You can combine multiple goals seamlessly.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(TrainingGoal.allCases, id: \.self) { goal in
                    let priority = profile.goals[goal] ?? 0
                    let active = priority > 0
                    Button {
                        store.update { data in
                            let current = data.training.profile.goals[goal] ?? 0
                            let next = current == 0 ? 3 : (current == 3 ? 2 : 0)
                            if next == 0 {
                                data.training.profile.goals.removeValue(forKey: goal)
                                if data.training.profile.goals.isEmpty { data.training.profile.goals[.general] = 3 }
                            } else {
                                data.training.profile.goals[goal] = next
                            }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: iconForGoal(goal))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(active ? Theme.mint : Theme.textTertiary)
                                Spacer()
                                if active {
                                    Text(priority >= 3 ? "Primary" : "Secondary")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(priority >= 3 ? Theme.onAccent : Theme.mint)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(priority >= 3 ? Theme.mint : Theme.mintTint))
                                }
                            }
                            Text(goal.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
                        .glassCard(cornerRadius: 18, highlighted: priority >= 3)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Step 2: Experience, Baseline & Joint Protection

    private var experienceAndJointsStep: some View {
        let profile = store.data.training.profile
        return VStack(alignment: .leading, spacing: 18) {
            Text("Experience & movement")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("We scale exercise selection, starting volume, and progression speed to where you are right now.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            VStack(spacing: 10) {
                ForEach(TrainingExperience.allCases, id: \.self) { level in
                    let selected = profile.experience == level
                    Button {
                        store.update { $0.training.profile.experience = level }
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(level.rawValue)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(experienceCaption(level))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? Theme.mint : Theme.textTertiary)
                        }
                        .padding(15)
                        .glassCard(cornerRadius: 18, highlighted: selected)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("JOINTS OR MOVEMENTS TO PROTECT (OPTIONAL)")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)

                let options: [(String, [TrainingMovement])] = [
                    ("Knees (skip deep squats/lunges)", [.squat, .lunge]),
                    ("Shoulders (skip overhead press)", [.overhead]),
                    ("Lower back (skip heavy hinge)", [.hinge]),
                    ("Impact (skip running)", [.run])
                ]
                ForEach(options, id: \.0) { label, moves in
                    let active = moves.allSatisfy { profile.restricted.contains($0) }
                    Button {
                        store.update { data in
                            if active {
                                moves.forEach { data.training.profile.restricted.remove($0) }
                            } else {
                                moves.forEach { data.training.profile.restricted.insert($0) }
                            }
                        }
                    } label: {
                        HStack {
                            Text(label)
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: active ? "checkmark.shield.fill" : "shield")
                                .foregroundStyle(active ? Theme.mint : Theme.textTertiary)
                        }
                        .padding(13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(active ? Theme.mintTint : Theme.subtleFill)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Step 3: Schedule, Duration & Equipment

    private var scheduleAndEquipmentStep: some View {
        let profile = store.data.training.profile
        let symbols = calendar.veryShortWeekdaySymbols
        return VStack(alignment: .leading, spacing: 20) {
            Text("Schedule & equipment")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.textPrimary)

            VStack(alignment: .leading, spacing: 10) {
                Text("TRAINING DAYS")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                HStack(spacing: 8) {
                    ForEach(1...7, id: \.self) { day in
                        let selected = profile.weekdays.contains(day)
                        Button {
                            store.update { data in
                                if selected && data.training.profile.weekdays.count > 1 {
                                    data.training.profile.weekdays.remove(day)
                                } else {
                                    data.training.profile.weekdays.insert(day)
                                }
                            }
                        } label: {
                            Text(symbols[day - 1])
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(Circle().fill(selected ? Theme.mint : Theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Unselected days become planned recovery days that preserve your consistency streak.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)

                let hasSplitSchedule = !profile.dayMaxMinutes.isEmpty
                Button {
                    store.update { data in
                        if hasSplitSchedule {
                            data.training.profile.dayMaxMinutes = [:]
                        } else {
                            let shortWeekday = max(15, data.training.profile.maxMinutes - 10)
                            let longWeekend = min(75, data.training.profile.maxMinutes + 15)
                            for d in 2...6 { data.training.profile.dayMaxMinutes[d] = shortWeekday }
                            data.training.profile.dayMaxMinutes[1] = longWeekend
                            data.training.profile.dayMaxMinutes[7] = longWeekend
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: hasSplitSchedule ? "checkmark.circle.fill" : "calendar.badge.clock")
                            .foregroundStyle(hasSplitSchedule ? Theme.mint : Theme.textSecondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Shorter weekdays, longer weekends")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(hasSplitSchedule
                                 ? "Weekdays \(max(15, profile.maxMinutes - 10))m · Weekends \(min(75, profile.maxMinutes + 15))m"
                                 : "Automatically trim weekday sessions and expand Saturday/Sunday")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(hasSplitSchedule ? Theme.mintTint : Theme.subtleFill)
                    )
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("SESSION LENGTH")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                HStack(spacing: 8) {
                    ForEach([20, 30, 45, 60], id: \.self) { mins in
                        let selected = abs(profile.maxMinutes - mins) <= 5
                        Button {
                            store.update { $0.training.profile.maxMinutes = mins }
                        } label: {
                            Text("\(mins) min")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Capsule().fill(selected ? Theme.mint : Theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("WHAT EQUIPMENT DO YOU HAVE?")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.mint)

                // Quick Preset Pills (Home Gym, Full Gym, Bodyweight)
                HStack(spacing: 8) {
                    ForEach(profile.locations) { loc in
                        let selected = profile.locationID == loc.id
                        Button {
                            store.update { $0.training.profile.locationID = loc.id }
                        } label: {
                            Text(loc.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    Capsule()
                                        .fill(selected ? Theme.mint : Theme.subtleFill)
                                        .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Exact Equipment Checklist (tap everything you own — updates your plan immediately!)
                let activeEquipment = profile.equipment
                Text(activeEquipment.isEmpty ? "Bodyweight only — tap any gear you own below:" : "Tap to toggle your exact equipment (\(activeEquipment.count) selected):")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(TrainingGear.allCases, id: \.self) { gear in
                        let owned = activeEquipment.contains(gear)
                        Button {
                            store.update { data in
                                let locID = data.training.profile.locationID
                                if let idx = data.training.profile.locations.firstIndex(where: { $0.id == locID }) {
                                    if data.training.profile.locations[idx].equipment.contains(gear) {
                                        data.training.profile.locations[idx].equipment.remove(gear)
                                    } else {
                                        data.training.profile.locations[idx].equipment.insert(gear)
                                    }
                                    data.training.refreshPlan(now: Date())
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: owned ? "checkmark.circle.fill" : gear.symbol)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(owned ? Theme.onAccent : Theme.mint)
                                    .frame(width: 18)
                                Text(gear.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(owned ? Theme.onAccent : Theme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(owned ? Theme.mint : Theme.subtleFill)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(owned ? Color.clear : Theme.borderSubtle, lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Step 4: Fuel & Coaching Style

    private var fuelAndCoachingStep: some View {
        let nutrition = store.data.nutrition.preferences
        let audio = store.data.preferences.audioCoach
        return VStack(alignment: .leading, spacing: 20) {
            Text("Coaching & fueling")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.textPrimary)

            VStack(alignment: .leading, spacing: 10) {
                Text("AUDIO COACHING STYLE")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                HStack(spacing: 8) {
                    ForEach(CoachingFrequency.allCases, id: \.self) { freq in
                        let selected = audio.frequency == freq
                        Button {
                            store.update { $0.preferences.audioCoach.frequency = freq }
                        } label: {
                            Text(freq.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Capsule().fill(selected ? Theme.mint : Theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("EATING PATTERN")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(NutritionDiet.allCases) { diet in
                            let selected = nutrition.diet == diet
                            Button {
                                store.update { $0.nutrition.preferences.diet = diet }
                            } label: {
                                Text(diet.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(Capsule().fill(selected ? Theme.mint : Theme.subtleFill))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("UNITS")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textTertiary)
                HStack(spacing: 8) {
                    unitPill("Metric (kg, km, mL)", selected: store.data.preferences.metric) {
                        store.update { $0.preferences.metric = true }
                    }
                    unitPill("Imperial (lb, mi, oz)", selected: !store.data.preferences.metric) {
                        store.update { $0.preferences.metric = false }
                    }
                }
            }

            Text("Nutrition tracking supports adequate fueling and hydration—never restrictive calorie targets. Every preference can be updated anytime in Profile.")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    // MARK: - Step 5: Personalized Program Review & Conversational Refinement

    private var programReviewStep: some View {
        let training = store.data.training
        let program = training.programSummary(now: Date(), calendar: calendar)

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR GENERATED PROGRAM")
                    .font(.caption2.weight(.bold))
                    .tracking(1.0)
                    .foregroundStyle(Theme.mint)
                Text(program.name)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(program.totalWeeks)-week phased block · \(program.daysPerWeek) days/week · ~\(training.profile.maxMinutes) min/session")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            // Outcomes & Phase roadmap
            VStack(alignment: .leading, spacing: 12) {
                Text("INTENDED OUTCOMES")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textSecondary)
                ForEach(program.outcomes, id: \.self) { outcome in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                        Text(outcome)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                    }
                }

                Divider().overlay(Theme.subtleFill)

                Text("TRAINING PHASES")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 6) {
                    ForEach(TrainingPhase.allCases, id: \.self) { ph in
                        let current = ph == program.phase
                        Text(ph.rawValue)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(current ? Theme.onAccent : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(current ? Theme.mint : Theme.subtleFill))
                    }
                }
                Text(program.progressionStrategy)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(16)
            .glassCard(cornerRadius: 20, highlighted: true)

            // Upcoming Week Schedule Preview
            VStack(alignment: .leading, spacing: 10) {
                Text("WEEK 1 SCHEDULE")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textSecondary)
                ForEach(training.plan.prefix(5)) { day in
                    let intensity = training.estimatedIntensity(for: day)
                    HStack(spacing: 12) {
                        Text(day.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(day.minutes) min · \(day.items.count) exercises · \(intensity.rawValue)")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        IntensityBars(intensity: intensity)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.subtleFill))
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 20)

            // Conversational refinement before accepting
            VStack(alignment: .leading, spacing: 10) {
                Label("Want any changes before starting?", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)

                HStack(spacing: 8) {
                    TextField("e.g. Make it 25 min, or switch to bodyweight…", text: $refineText)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .submitLabel(.send)
                        .onSubmit { applyConversationalRefinement() }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.subtleFill))

                    Button {
                        applyConversationalRefinement()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                    .disabled(refineText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !refineReply.isEmpty {
                    Text(refineReply)
                        .font(.caption)
                        .foregroundStyle(Theme.mint)
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 18)
        }
    }

    // MARK: - Bottom CTA

    private var bottomNavigationBar: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: .bottom)
                .frame(height: 18)
            Button {
                if step < totalSteps - 1 {
                    if step == 0 {
                        applyParsedInsightsIfNeeded()
                    }
                    if step == totalSteps - 2 {
                        store.update { $0.refreshPlan(now: Date()) }
                    }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        step += 1
                    }
                } else {
                    completeOnboarding()
                }
            } label: {
                Text(step < totalSteps - 1 ? "Continue" : (isRevising ? "Save Updated Program" : "Accept & Start Program"))
                    .font(.headline)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(Theme.mint))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            .background(Theme.bg)
        }
    }

    // MARK: - Helpers

    private func applyParsedInsightsIfNeeded() {
        let trimmedName = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        let insights = parsedInsights
        store.update { data in
            data.preferences.displayName = trimmedName
            data.preferences.onboardingGoalNote = goalPromptText
            if !insights.goals.isEmpty {
                data.training.profile.goals = insights.goals
            }
            if let exp = insights.experience {
                data.training.profile.experience = exp
            }
            if let loc = insights.locationID, data.training.profile.locations.contains(where: { $0.id == loc }) {
                data.training.profile.locationID = loc
            }
            if let mins = insights.maxMinutes {
                data.training.profile.maxMinutes = mins
            }
            if let days = insights.daysPerWeek {
                data.training.profile.weekdays = OnboardingInterpreter.suggestedWeekdays(count: days)
            }
            if !insights.restrictions.isEmpty {
                data.training.profile.restricted.formUnion(insights.restrictions)
            }
        }
    }

    private func applyConversationalRefinement() {
        let text = refineText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        refineText = ""
        let topic = CoachTopic.local(text, training: store.data.training)
        let reply = CoachEngine.reply(topic, question: text, data: store.data)
        if let edit = reply.edit {
            store.update { _ = edit.apply(to: &$0.training) }
            refineReply = "Updated: \(edit.actionTitle)."
        } else {
            let extra = OnboardingInterpreter.parse(text)
            if !extra.tags.isEmpty {
                store.update { data in
                    if !extra.goals.isEmpty { data.training.profile.goals = extra.goals }
                    if let loc = extra.locationID { data.training.profile.locationID = loc }
                    if let mins = extra.maxMinutes { data.training.profile.maxMinutes = mins }
                    if let days = extra.daysPerWeek { data.training.profile.weekdays = OnboardingInterpreter.suggestedWeekdays(count: days) }
                    data.refreshPlan(now: Date())
                }
                refineReply = "Adjusted program for: \(extra.tags.joined(separator: ", "))."
            } else {
                refineReply = reply.text
            }
        }
    }

    private func completeOnboarding() {
        store.update {
            $0.preferences.onboarded = true
            $0.preferences.onboardingStep = 0
            $0.refreshPlan(now: Date())
        }
        AppSoundEngine.shared.play(.workoutStart, prefs: store.data.preferences.audioCoach)
        if isRevising {
            onFinished?()
            dismiss()
        }
    }

    private func unitPill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Capsule().fill(selected ? Theme.mint : Theme.subtleFill))
        }
        .buttonStyle(.plain)
    }

    private func iconForGoal(_ goal: TrainingGoal) -> String {
        switch goal {
        case .strength: return "dumbbell.fill"
        case .muscle: return "figure.strengthtraining.traditional"
        case .fatLoss: return "flame.fill"
        case .endurance: return "heart.circle.fill"
        case .running: return "figure.run"
        case .walking: return "figure.walk"
        case .cycling: return "bicycle"
        case .mobility: return "figure.cooldown"
        case .bodyweight: return "figure.core.training"
        case .general: return "sparkles"
        }
    }

    private func experienceCaption(_ level: TrainingExperience) -> String {
        switch level {
        case .beginner: return "New or returning · 6-week foundation block, clear pacing"
        case .intermediate: return "Training consistently · 8-week progressive build"
        case .advanced: return "Experienced · higher volume, barbell & compound options"
        }
    }
}
