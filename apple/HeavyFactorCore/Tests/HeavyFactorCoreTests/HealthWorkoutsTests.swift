import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct HealthWorkoutsTests {
    func workout(_ id: String, _ day: String, minutes: Double = 60, ended: Bool = true) -> Workout {
        var w = Workout(id: id, name: "B1", startedAt: DayKey.date(day).addingTimeInterval(18 * 3600))
        if ended { w.endedAt = ISODate.string(w.startDate.addingTimeInterval(minutes * 60)) }
        return w
    }

    @Test func sendsOnlyFinishedWorkoutsFromTheApp() {
        let list = [
            workout("app-2", "2026-12-20"),
            workout("hevy-abc", "2026-12-07"),
            workout("andamento", "2026-12-21", ended: false),
            workout("curto", "2026-12-21", minutes: 0.5),
            workout("app-1", "2026-12-19"),
        ]
        let out = HealthWorkouts.pending(list, sent: [], inHealthIds: [], inHealthStarts: [])
        #expect(out.map(\.id) == ["app-1", "app-2"])
    }

    @Test func skipsWhatWasSentOrIsAlreadyInHealth() {
        let a = workout("a", "2026-12-18"), b = workout("b", "2026-12-19"), c = workout("c", "2026-12-20"), d = workout("d", "2026-12-21")
        let out = HealthWorkouts.pending([a, b, c, d], sent: ["a"], inHealthIds: ["b"],
                                         inHealthStarts: [c.startDate.addingTimeInterval(45)])
        #expect(out.map(\.id) == ["d"])
    }

    @Test func respectsTheStartWindow() {
        let old = workout("old", "2026-11-01"), new = workout("new", "2026-12-20")
        let out = HealthWorkouts.pending([old, new], sent: [], inHealthIds: [], inHealthStarts: [],
                                         since: DayKey.date("2026-12-01"))
        #expect(out.map(\.id) == ["new"])
    }
}
