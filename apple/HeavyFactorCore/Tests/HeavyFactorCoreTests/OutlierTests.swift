import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct OutlierTests {
    func set(_ kg: Double, _ reps: Int) -> WorkoutSet { WorkoutSet(weightKg: kg, reps: reps, done: true) }

    @Test func typoSetsDoNotCountAsRecords() {
        let normal = [set(30, 10), set(32, 9), set(32, 8), set(30, 12), set(34, 8), set(30, 11)]
        let typos = [set(30, 84), set(35, 511)]
        let ok = TrainingMath.plausibility(normal + typos)
        #expect(!ok(typos[0]) && !ok(typos[1]))
        #expect(normal.allSatisfy(ok))
        let pr = TrainingMath.records(normal + typos, plausible: ok)
        #expect(pr.mostReps == 12)
        #expect(pr.best1RM < 45)
    }

    @Test func fewSetsOnlyAbsoluteLimit() {
        let ok = TrainingMath.plausibility([set(20, 40)])
        #expect(ok(set(20, 40)))
        #expect(!ok(set(20, 300)))
    }
}
