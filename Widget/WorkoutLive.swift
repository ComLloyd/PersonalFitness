import ActivityKit
import SwiftUI
import WidgetKit

@main
struct WorkoutLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                Label(context.attributes.title, systemImage: "dumbbell.fill").font(.headline)
                progress(context.state)
            }.padding().activityBackgroundTint(.black.opacity(0.85)).foregroundStyle(.white)
                .widgetURL(URL(string: "fitnessjournal://workout"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "dumbbell.fill") }
                DynamicIslandExpandedRegion(.center) { Text(context.attributes.title).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { progress(context.state) }
            } compactLeading: { Image(systemName: "dumbbell.fill") }
              compactTrailing: { Text("\(context.state.completed)/\(context.state.planned)").monospacedDigit() }
              minimal: { Image(systemName: context.state.paused ? "pause.fill" : "dumbbell.fill") }
              .widgetURL(URL(string: "fitnessjournal://workout"))
        }
    }
    @ViewBuilder private func progress(_ value: WorkoutAttributes.ContentState) -> some View {
        HStack {
            Text(value.paused ? "Paused" : "\(value.completed) of \(value.planned) sets")
            Spacer()
            if let end = value.restUntil, end > Date(), !value.paused {
                Text(timerInterval: Date.distantPast...end, countsDown: true).monospacedDigit().accessibilityLabel("Rest remaining")
            }
        }
    }
}
