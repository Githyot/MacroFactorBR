import Testing
@testable import HeavyFactorCore

@Suite struct WaterGoalTests {
    @Test func weightBased() {
        #expect(WaterGoal.ml(weightKg: 70.8, sex: .male, trainingDay: false) == 2_500)
        #expect(WaterGoal.ml(weightKg: 70.8, sex: .male, trainingDay: true) == 3_000)
    }

    @Test func floorBySex() {
        #expect(WaterGoal.ml(weightKg: 45, sex: .female, trainingDay: false) == 1_600)
        #expect(WaterGoal.ml(weightKg: 50, sex: .male, trainingDay: false) == 2_000)
    }
}
