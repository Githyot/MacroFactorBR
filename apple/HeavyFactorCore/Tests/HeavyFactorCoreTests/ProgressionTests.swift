import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct ProgressionTests {
    let machine = TrainingLibrary.exercises.first { $0.id == "supino-maquina" }!

    func session(_ day: String, _ sets: [(Double, Int)]) -> Workout {
        var w = Workout(name: "A1", startedAt: DayKey.date(day))
        w.exercises = [WorkoutExercise(exerciseId: machine.id, sets: sets.map { WorkoutSet(weightKg: $0.0, reps: $0.1, done: true) })]
        w.endedAt = ISODate.string(DayKey.date(day).addingTimeInterval(3600))
        return w
    }

    @Test func keepAndAddReps() {
        let p = TrainingMath.plan(machine, history: [session("2026-12-10", [(70, 10), (70, 9), (70, 8)])], setCount: 3, repRange: (8, 12))
        #expect(p.action == .keep && p.weightKg == 70)
        #expect(p.reps == [11, 10, 9])
    }

    @Test func increaseWhenAllAtTop() {
        let p = TrainingMath.plan(machine, history: [session("2026-12-10", [(70, 12), (70, 12), (70, 12)])], setCount: 3, repRange: (8, 12))
        #expect(p.action == .increase && p.weightKg == 75 && p.reps == [8, 8, 8])
    }

    @Test func rampAndBigDropNotes() {
        // Como no print do HP: 30 × 8, 55 × 8, 70 × 10.
        let p = TrainingMath.plan(machine, history: [session("2026-12-10", [(30, 8), (55, 8), (70, 10)])], setCount: 3, repRange: (6, 10))
        #expect(p.weightKg == 70)
        #expect(p.notes.contains { $0.contains("mudou entre as séries") })
        let q = TrainingMath.plan(machine, history: [session("2026-12-10", [(70, 12), (70, 7)])], setCount: 2)
        #expect(q.notes.contains { $0.contains("mais de 3") })
    }

    @Test func decreaseAndStall() {
        let d = TrainingMath.plan(machine, history: [session("2026-12-10", [(90, 5), (90, 4)])], setCount: 2, repRange: (8, 12))
        #expect(d.action == .decrease && d.weightKg == 85)
        let h = [session("2026-12-01", [(70, 10), (70, 9)]), session("2026-12-05", [(70, 10), (70, 9)]), session("2026-12-09", [(70, 9), (70, 9)])]
        #expect(TrainingMath.plan(machine, history: h, setCount: 2).notes.contains { $0.contains("sem evoluir") })
    }

    @Test func routineStartsWithPlannedWeight() {
        let ex = Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) })
        let r = Routine(name: "A1", exercises: [RoutineExercise(exerciseId: machine.id, sets: 3)])
        let w = TrainingMath.workout(from: r, history: [session("2026-12-10", [(30, 8), (55, 8), (70, 10)])], exercises: ex)
        #expect(w.exercises[0].sets.allSatisfy { $0.weightKg == 70 })
    }
}

@Suite struct RestCategoryTests {
    @Test func categories() {
        let lib = Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) })
        func cat(_ id: String) -> TrainingMath.RestCategory? { lib[id].map(TrainingMath.restCategory) }
        #expect(cat("agachamento-livre") == .bigCompound)
        #expect(cat("supino-reto-barra") == .compound)
        #expect(cat("rosca-direta") == .isolated)
        #expect(cat("elevacao-lateral") == .isolated)
        #expect(cat("panturrilha-pe") == .isolated)
        #expect(TrainingMath.RestCategory.bigCompound.suggested == 180)
    }
}
