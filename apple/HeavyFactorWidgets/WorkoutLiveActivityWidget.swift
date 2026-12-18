import ActivityKit
import SwiftUI
import WidgetKit

@main
struct HeavyFactorWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivityWidget()
    }
}

/// Treino em andamento na tela bloqueada e na Dynamic Island, como no Hevy.
struct WorkoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(context.attributes.workoutName).lineLimit(1)
                    } icon: {
                        Image(systemName: "dumbbell.fill").foregroundStyle(.blue)
                    }
                    .font(.subheadline.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.attributes.startedAt, style: .timer)
                        .font(.subheadline.monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 80, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(s.exerciseName).font(.headline).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(s.setLabel).font(.caption).foregroundStyle(.secondary)
                        }
                        RestRow(state: s)
                    }
                }
            } compactLeading: {
                Image(systemName: s.restEnd != nil ? "timer" : "dumbbell.fill")
                    .foregroundStyle(s.restEnd != nil ? .orange : .blue)
            } compactTrailing: {
                Group {
                    if let start = s.restStart, let end = s.restEnd, end > start {
                        Text(timerInterval: start...end, countsDown: true)
                            .foregroundStyle(.orange)
                    } else {
                        Text(context.attributes.startedAt, style: .timer)
                    }
                }
                .font(.caption.monospacedDigit())
                .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: s.restEnd != nil ? "timer" : "dumbbell.fill")
                    .foregroundStyle(s.restEnd != nil ? .orange : .blue)
            }
            .keylineTint(.blue)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        let s = context.state
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(context.attributes.workoutName, systemImage: "dumbbell.fill")
                    .font(.headline).lineLimit(1)
                Spacer(minLength: 8)
                Text(context.attributes.startedAt, style: .timer)
                    .font(.headline.monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 90, alignment: .trailing)
            }
            HStack {
                Text(s.exerciseName).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Text("\(s.setLabel) · \(s.completedSets)/\(s.totalSets) séries")
                    .font(.caption).foregroundStyle(.secondary)
            }
            RestRow(state: s)
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}

private struct RestRow: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        if let start = state.restStart, let end = state.restEnd, end > start {
            HStack(spacing: 10) {
                Image(systemName: "timer").foregroundStyle(.orange)
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(.orange)
                Text(timerInterval: start...end, countsDown: true)
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 52, alignment: .trailing)
            }
        }
    }
}
