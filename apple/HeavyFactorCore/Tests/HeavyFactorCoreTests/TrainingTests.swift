import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct TrainingTests {
    let bench = TrainingLibrary.exercises.first { $0.id == "supino-reto-barra" }!

    func workout(_ day: String, sets: [WorkoutSet]) -> Workout {
        var w = Workout(name: "A", startedAt: DayKey.date(day))
        w.exercises = [WorkoutExercise(exerciseId: bench.id, sets: sets)]
        w.endedAt = ISODate.string(DayKey.date(day).addingTimeInterval(3600))
        return w
    }

    @Test func libraryLoads() {
        #expect(TrainingLibrary.exercises.count > 250)
        #expect(TrainingLibrary.programs.count >= 5)
        #expect(bench.frames?.count == 2)
        #expect(TrainingLibrary.search(TrainingLibrary.exercises, query: "supino", muscle: .peito).first?.primary == .peito)
    }

    @Test func recordsAndSuggestion() {
        let old = workout("2026-01-01", sets: [WorkoutSet(weightKg: 80, reps: 8, done: true)])
        let new = workout("2026-01-08", sets: [WorkoutSet(weightKg: 85, reps: 8, done: true), WorkoutSet(type: .warmup, weightKg: 100, reps: 1, done: true)])
        let recs = TrainingMath.newRecords(new, history: [old, new])
        #expect(recs.contains { $0.kind == .carga && $0.value == 85 })
        #expect(new.volume == 680)

        let s = TrainingMath.suggestNext(bench, last: [WorkoutSet(weightKg: 80, reps: 12, done: true)], repRange: (8, 12))
        #expect(s?.weightKg == 82.5)
        #expect(s?.reps == 8)
    }

    @Test func routineUsesLastWeights() {
        let old = workout("2026-01-01", sets: [WorkoutSet(weightKg: 70, reps: 10, done: true)])
        let r = Routine(name: "Peito", exercises: [RoutineExercise(exerciseId: bench.id, sets: 3)])
        let w = TrainingMath.workout(from: r, history: [old])
        #expect(w.exercises[0].sets.count == 3)
        #expect(w.exercises[0].sets.allSatisfy { $0.weightKg == 70 })
    }

    @Test func streakAndWeeks() {
        let list = [workout("2026-03-02", sets: [WorkoutSet(weightKg: 1, reps: 1, done: true)]),
                    workout("2026-03-10", sets: [WorkoutSet(weightKg: 1, reps: 1, done: true)])]
        #expect(TrainingMath.weekStart("2026-03-08") == "2026-03-02") // domingo → segunda anterior
        #expect(TrainingMath.weekStreak(list, today: "2026-03-18") == 2)
        #expect(TrainingMath.weeklyTotals(list, weeks: 4, today: "2026-03-18").map(\.workouts) == [0, 1, 1, 0])
    }

    @Test func plates() {
        let p = TrainingMath.platesPerSide(100)
        #expect(p.plates == [25, 15])
        #expect(p.remainderKg == 0)
    }

    @Test func workoutJsonMatchesTypeScript() throws {
        let json = #"{"id":"w1","name":"A","startedAt":"2026-01-01T10:00:00.000Z","exercises":[{"exerciseId":"x","restSec":90,"repRange":[8,12],"sets":[{"type":"normal","weightKg":50,"reps":10,"done":true}]}]}"#
        let w = try JSONDecoder().decode(Workout.self, from: Data(json.utf8))
        #expect(w.exercises[0].range == (8, 12))
        #expect(w.startDate == ISODate.parse("2026-01-01T10:00:00Z"))
    }
}

@Suite struct SupplementTests {
    @Test func presetsAndSchedule() {
        #expect(SupplementMath.presets.contains { $0.presetId == "creatina" })
        let b12 = SupplementMath.presets.first { $0.presetId == "b12" }!.supplement
        // 2026-03-02 é segunda (1), 2026-03-03 é terça
        #expect(b12.scheduledDoses(on: "2026-03-02") == 1)
        #expect(b12.scheduledDoses(on: "2026-03-03") == 0)
    }

    @Test func adherenceAndLimits() {
        let c = Supplement(id: "c", name: "Creatina", kind: .suplemento, dose: 5, unit: .g)
        let d = Supplement(id: "d", name: "D3", kind: .vitamina, dose: 2000, unit: .UI, nutrients: [.vitaminD: 50])
        let all = ["c": c, "d": d]
        #expect(SupplementMath.adherence(all, log: ["2026-01-01": ["c": 1]], days: ["2026-01-01"]) == 0.5)
        let n = SupplementMath.nutrients(all, taken: ["d": 3])
        #expect(n[.vitaminD] == 150)
        #expect(SupplementMath.warnings(food: [:], supplements: n).first?.key == .vitaminD)
        #expect(c.doseText == "5 g")
    }

    @Test func backupRotation() {
        let names = (1...35).map { BackupFiles.name(for: String(format: "2026-01-%02d", $0 > 31 ? 31 : $0)) } + ["outro.json"]
        #expect(BackupFiles.day(fromName: "HeavyFactor-backup-2026-01-05.json") == "2026-01-05")
        #expect(BackupFiles.day(fromName: "outro.json") == nil)
        let del = BackupFiles.toDelete(Array(Set(names)), keep: 30)
        #expect(del.count == 1)
        #expect(del.first == "HeavyFactor-backup-2026-01-01.json")
    }
}
