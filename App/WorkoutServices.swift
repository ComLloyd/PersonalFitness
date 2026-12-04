import ActivityKit
import Foundation
import UserNotifications

struct WorkoutPresentation: Equatable {
    var id: UUID?
    var title = ""
    var state = WorkoutAttributes.ContentState(completed: 0, planned: 0, paused: false)
    init(_ data: AppData) {
        guard data.preferences.liveWorkout, let workout = data.training.active else { return }
        id = workout.id
        title = workout.title
        state = .init(completed: workout.completedCount, planned: workout.targetCount, paused: workout.pausedAt != nil, restUntil: workout.restUntil)
    }
}
@MainActor enum WorkoutServices {
    static func sync(_ current: WorkoutPresentation) async {
        #if WORKOUT_LIVE
        for activity in Activity<WorkoutAttributes>.activities where activity.attributes.workoutID != current.id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard !Task.isCancelled, let id = current.id, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: current.state, staleDate: nil)
        if let activity = Activity<WorkoutAttributes>.activities.first(where: { $0.attributes.workoutID == id }) {
            await activity.update(content)
        } else {
            _ = try? Activity.request(attributes: WorkoutAttributes(workoutID: id, title: current.title), content: content, pushType: nil)
        }
        #endif
    }
}

struct ReminderSchedule: Equatable {
    struct Item: Equatable {
        var id: String, title: String, message: String
        var date: Date
    }
    var items = [Item]()
    var milestone: Int?
    init(_ data: AppData, now: Date = Date()) {
        guard data.preferences.onboarded else { return }
        let calendar = Calendar.current
        let p = data.preferences
        if p.workoutReminder {
            for day in data.training.plan where !day.items.isEmpty && day.date != data.training.active?.planDate {
                let time = calendar.date(bySettingHour: p.reminderHour, minute: p.reminderMinute, second: 0, of: day.date)
                if let time, time > now {
                    items.append(.init(id: "fitness.plan.\(Int(day.date.timeIntervalSince1970))", title: "Your planned session", message: day.title, date: time))
                }
            }
        }
        if p.restReminder, let workout = data.training.active, workout.pausedAt == nil, let date = workout.restUntil, date > now {
            items.append(.init(id: "fitness.rest", title: "Rest timer finished", message: "Continue when you feel ready.", date: date))
        }
        if p.recoveryReminder, let last = data.training.history.max(by: { $0.startedAt < $1.startedAt }),
           let next = calendar.date(byAdding: .day, value: 1, to: last.startedAt),
           let date = calendar.date(bySettingHour: p.reminderHour, minute: p.reminderMinute, second: 0, of: next),
           data.activity.recoveryDays.contains(calendar.startOfDay(for: date)), date > now {
            items.append(.init(id: "fitness.recovery", title: "Recovery day", message: "Check in with how you feel after your last session.", date: date))
        }
        if p.milestoneReminder, [1,5,10,25,50,100,250,500].contains(data.training.history.count),
           let date = data.training.history.last?.sets.last?.completedAt, abs(now.timeIntervalSince(date)) < 3600 {
            milestone = data.training.history.count
        }
    }
}
@MainActor enum ReminderService {
    static func sync(_ schedule: ReminderSchedule) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        let desired = Set(schedule.items.map(\.id))
        let obsolete = pending.map(\.identifier).filter { $0.hasPrefix("fitness.") && !$0.hasPrefix("fitness.milestone.") && !desired.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        let settings = await center.notificationSettings()
        guard [.authorized,.provisional,.ephemeral].contains(settings.authorizationStatus) else { return }
        for item in schedule.items {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.message
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute,.second], from: item.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(.init(identifier: item.id, content: content, trigger: trigger))
        }
        if let count = schedule.milestone {
            let id = "fitness.milestone.\(count)"
            guard !UserDefaults.standard.bool(forKey: id), !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            content.title = "Training milestone"
            content.body = "\(count) completed \(count == 1 ? "session" : "sessions") in your journal."
            do {
                try await center.add(.init(identifier: id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
                UserDefaults.standard.set(true, forKey: id)
            } catch { return }
        }
    }
}
