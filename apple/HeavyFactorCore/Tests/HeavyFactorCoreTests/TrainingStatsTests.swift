import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct TrainingStatsTests {
    func w(_ day: String, _ ex: String, sets: Int) -> Workout {
        var w = Workout(name: "T", startedAt: DayKey.date(day))
        w.exercises = [WorkoutExercise(exerciseId: ex, sets: (0..<sets).map { _ in
            var s = WorkoutSet(weightKg: 50); s.reps = 10; s.done = true; return s })]
        w.endedAt = ISODate.string(DayKey.date(day).addingTimeInterval(3600))
        return w
    }

    @Test func monthsAndGroups() {
        let ex = Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) })
        let list = [w("2026-11-03", "supino-maquina", sets: 3), w("2026-11-20", "leg-press", sets: 4), w("2026-12-02", "leg-press", sets: 2)]
        #expect(TrainingStats.monthRange("2026-02") == ("2026-02-01", "2026-02-28"))
        #expect(TrainingStats.addMonths(-1, to: "2026-01") == "2025-12")
        let months = TrainingStats.monthly(list, months: 3, endingAt: "2026-12")
        #expect(months.map(\.month) == ["2026-10", "2026-11", "2026-12"])
        #expect(months[1].summary.workouts == 2)
        #expect(months[1].summary.sets == 7)
        let groups = TrainingStats.setsPerGroup(list, exercises: ex, from: "2026-11-01", to: "2026-11-30")
        #expect(groups[.pernas] ?? 0 >= 4)
        #expect(groups[.peito] == 3)
        #expect(TrainingStats.exerciseCounts(list, from: "2026-11-01", to: "2026-12-31").first?.exerciseId == "leg-press")
        let weeks = TrainingStats.weeklyMuscleSets(list, exercises: ex, weeks: 3, today: "2026-12-03")
        #expect(weeks.count == 3 && weeks.last?.weekStart == "2026-11-30")
    }
}

@Suite(.serialized) struct WarmupAndWeekTests {
    @Test func warmupsOnFirstExerciseOfEachGroup() {
        let ex = Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) })
        var w = Workout(name: "A1")
        w.exercises = [WorkoutExercise(exerciseId: "supino-maquina", sets: [WorkoutSet(weightKg: 70), WorkoutSet(weightKg: 70)]),
                       WorkoutExercise(exerciseId: "supino-inclinado-maquina", sets: [WorkoutSet(weightKg: 60)]),
                       WorkoutExercise(exerciseId: "puxada-frente", sets: [WorkoutSet(weightKg: 55)])]
        let out = TrainingMath.addingWarmups(w, exercises: ex)
        #expect(out.exercises[0].sets.count == 4)
        #expect(out.exercises[0].sets[0].type == .warmup && out.exercises[0].sets[0].reps == 10)
        #expect(out.exercises[0].sets[0].weightKg == 35)
        #expect(out.exercises[1].sets.count == 1) // mesmo grupo (peito): sem aquecimento
        #expect(out.exercises[2].sets.first?.type == .warmup)
    }

    @Test func sundayWeeks() {
        defer { TrainingMath.firstWeekday = 2 }
        #expect(TrainingMath.weekStart("2026-12-17") == "2026-12-14")
        TrainingMath.firstWeekday = 1
        #expect(TrainingMath.weekStart("2026-12-17") == "2026-12-13")
        #expect(TrainingMath.weekStart("2026-12-13") == "2026-12-13")
    }
}
