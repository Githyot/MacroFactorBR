import Testing
@testable import HeavyFactorCore

@Suite struct StepGoalTests {
    @Test func byGoalAndAge() {
        #expect(StepGoal.suggested(goal: .cut, age: 30) == 10_000)
        #expect(StepGoal.suggested(goal: .bulk, age: 30) == 8_000)
        #expect(StepGoal.suggested(goal: .recomp, age: 30) == 9_000)
        #expect(StepGoal.suggested(goal: .cut, age: 65) == 9_000)
        #expect(StepGoal.suggested(goal: .bulk, age: 65) == 7_000)
    }
}
