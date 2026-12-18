import ActivityKit
import Foundation
import HeavyFactorCore

/// Mantém o treino em andamento na Dynamic Island e na tela bloqueada.
@MainActor
final class WorkoutLiveActivity {
    static let shared = WorkoutLiveActivity()

    private var activity: Activity<WorkoutActivityAttributes>?
    private var lastState: WorkoutActivityAttributes.ContentState?
    private var restStart: Date?
    private var restEnd: Date?

    private init() {
        // Retoma a que ficou aberta se o app foi fechado no meio do treino.
        activity = Activity<WorkoutActivityAttributes>.activities.first
    }

    func setRest(end: Date?, total: Int, store: AppStore) {
        restEnd = end
        restStart = end.map { $0.addingTimeInterval(-TimeInterval(max(total, 1))) }
        sync(store)
    }

    /// Chamado quando o treino muda (série marcada, exercício novo, fim).
    func sync(_ store: AppStore) {
        guard let w = store.state.activeWorkout else {
            end()
            return
        }
        if let e = restEnd, e < .now { restEnd = nil; restStart = nil }
        let state = makeState(w, exercises: store.exercisesById)

        if let a = activity, a.attributes.workoutId == w.id, a.activityState == .active || a.activityState == .stale {
            guard state != lastState else { return }
            lastState = state
            Task { await a.update(ActivityContent(state: state, staleDate: nil)) }
            return
        }
        end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attrs = WorkoutActivityAttributes(workoutId: w.id, workoutName: w.name, startedAt: w.startDate)
        activity = try? Activity.request(attributes: attrs, content: ActivityContent(state: state, staleDate: nil))
        lastState = state
    }

    func end() {
        restEnd = nil
        restStart = nil
        lastState = nil
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil
        for a in all { Task { await a.end(nil, dismissalPolicy: .immediate) } }
    }

    private func makeState(_ w: Workout, exercises: [String: Exercise]) -> WorkoutActivityAttributes.ContentState {
        let total = w.exercises.reduce(0) { $0 + $1.sets.count }
        let current = w.exercises.first { $0.sets.contains { !$0.done } } ?? w.exercises.last
        let name = current.flatMap { exercises[$0.exerciseId]?.name } ?? "Treino"
        var label = ""
        if let c = current {
            let next = (c.sets.firstIndex { !$0.done } ?? (c.sets.count - 1)) + 1
            label = "Série \(next) de \(c.sets.count)"
        }
        return .init(exerciseName: name, setLabel: label, completedSets: w.completedSets, totalSets: total,
                     restStart: restStart, restEnd: restEnd)
    }
}
