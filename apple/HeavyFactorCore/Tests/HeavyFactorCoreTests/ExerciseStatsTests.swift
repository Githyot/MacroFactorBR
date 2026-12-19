import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct ExerciseStatsTests {
    @Test func recordsAndRepRecords() {
        var w = Workout(name: "B1")
        w.endedAt = ISODate.string(.now)
        w.exercises = [WorkoutExercise(exerciseId: "leg", sets: [
            WorkoutSet(type: .warmup, weightKg: 120, reps: 9, done: true),
            WorkoutSet(weightKg: 200, reps: 15, done: true),
            WorkoutSet(weightKg: 230, reps: 8, done: true),
            WorkoutSet(weightKg: 300, reps: 3, done: false),
        ])]
        let s = ExerciseStats.sessions([w], exerciseId: "leg")
        #expect(s.count == 1)
        let r = ExerciseStats.records(s)
        #expect(r.heaviestKg == 230)
        #expect(r.bestSet?.weightKg == 200 && r.bestSet?.reps == 15)
        #expect(r.bestSessionVolume == 200 * 15 + 230 * 8)
        #expect(s[0].totalReps == 23)
        let reps = ExerciseStats.repRecords(s)
        #expect(reps.map(\.reps) == [8, 15])
    }
}
