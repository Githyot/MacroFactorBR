import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct RoutineCycleTests {
    let rs = ["A1", "B1", "A2", "B2"].map { Routine(id: $0, name: $0) }

    @Test func noHistoryKeepsOrder() {
        #expect(RoutineCycle.rotated(rs, history: []).map(\.id) == ["A1", "B1", "A2", "B2"])
    }

    @Test func lastDoneGoesToTheEnd() {
        let h = [Workout(name: "A1", routineId: "A1", startedAt: DayKey.date("2026-12-10")),
                 Workout(name: "B1", routineId: "B1", startedAt: DayKey.date("2026-12-12"))]
        #expect(RoutineCycle.rotated(rs, history: h).map(\.id) == ["A2", "B2", "A1", "B1"])
    }

    @Test func matchesImportedWorkoutsByName() {
        let h = [Workout(name: "b2", startedAt: DayKey.date("2026-12-12"))]
        #expect(RoutineCycle.rotated(rs, history: h).map(\.id) == ["A1", "B1", "A2", "B2"])
        let h2 = [Workout(name: "A2", startedAt: DayKey.date("2026-12-12"))]
        #expect(RoutineCycle.rotated(rs, history: h2).first?.id == "B2")
    }
}
