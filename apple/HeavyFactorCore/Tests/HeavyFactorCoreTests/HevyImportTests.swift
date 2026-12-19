import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct HevyImportTests {
    let utc = TimeZone(identifier: "UTC")!
    var existing: [String: Exercise] { Dictionary(uniqueKeysWithValues: TrainingLibrary.exercises.map { ($0.id, $0) }) }

    let workoutsCSV = """
    "title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
    "B1 🦀","7 Dec 2026, 19:47","7 Dec 2026, 20:51","","Leg Press (Machine)",,"",0,"warmup",120,9,,,
    "B1 🦀","7 Dec 2026, 19:47","7 Dec 2026, 20:51","","Leg Press (Machine)",,"",1,"normal",230,8,,,8.5
    "B1 🦀","7 Dec 2026, 19:47","7 Dec 2026, 20:51","","Ab Scissors",0,"nota, com vírgula",0,"normal",,15,,,
    "B1 🦀","7 Dec 2026, 19:47","7 Dec 2026, 20:51","","Plank",0,"",0,"normal",,,,60,
    "A1","1 Dec 2026, 08:00","1 Dec 2026, 09:00","","Leg Press (Machine)",,"",0,"normal",200,10,,,
    """

    @Test func workouts() throws {
        let r = HevyImport.workouts(from: workoutsCSV, existing: existing, timeZone: utc)
        #expect(r.workouts.count == 2)
        let b1 = try #require(r.workouts.first { $0.name == "B1 🦀" })
        #expect(b1.exercises.map(\.exerciseId).first == "leg-press")
        #expect(b1.exercises[0].sets.map(\.type) == [.warmup, .normal])
        #expect(b1.exercises[0].sets[1].rpe == 8.5)
        #expect(b1.exercises[1].notes == "nota, com vírgula")
        #expect(b1.exercises[1].supersetId != nil && b1.exercises[1].supersetId == b1.exercises[2].supersetId)
        #expect(b1.exercises[2].exerciseId == "prancha")
        #expect(b1.exercises[2].sets[0].durationSec == 60)
        #expect(b1.durationMin() == 64)
        #expect(r.unmatched == ["Ab Scissors"])
        #expect(r.customExercises.first?.kind == .bodyweight_reps)
        #expect(r.customExercises.first?.primary == .abdomen)
        // Reimportar dá os mesmos ids (não duplica)
        #expect(HevyImport.workouts(from: workoutsCSV, existing: existing, timeZone: utc).workouts.map(\.id) == r.workouts.map(\.id))
        #expect(r.routines.count == 2)
        #expect(r.routines.first { $0.name == "A1" }?.exercises.first?.sets == 1)
        #expect(HevyImport.kind(of: workoutsCSV) == .workouts)
    }

    @Test func measurements() {
        let csv = """
        "date","weight_kg","fat_percent","neck_cm","shoulder_cm","chest_cm","left_bicep_cm","right_bicep_cm","left_forearm_cm","right_forearm_cm","abdomen_cm","waist_cm","hips_cm","left_thigh_cm","right_thigh_cm","left_calf_cm","right_calf_cm"
        "10 Dec 2026, 00:00",71.8,24,,,,,,,,,80,,,,,
        "8 Aug 2025, 00:00",63.6,,,,,,,,,,,,,,,
        """
        #expect(HevyImport.kind(of: csv) == .measurements)
        let m = HevyImport.measurements(from: csv, timeZone: utc)
        #expect(m.map(\.date) == ["2025-08-08", "2026-12-10"])
        #expect(m[1].fatPercent == 24)
        #expect(m[1].cm["waist"] == 80)
    }
}
