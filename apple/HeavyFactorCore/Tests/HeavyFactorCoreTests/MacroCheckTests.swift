import Testing
@testable import HeavyFactorCore

@Suite struct MacroCheckTests {
    @Test func croissantDoesNotAddUp() {
        // 305 kcal, mas os macros dão ~190.
        #expect(MacroCheck.isSuspicious([.kcal: 305, .protein: 8, .carbs: 30, .fat: 4.5]))
        #expect(!MacroCheck.isSuspicious([.kcal: 406, .protein: 8, .carbs: 45, .fat: 21]))
        #expect(!MacroCheck.isSuspicious([.kcal: 40, .carbs: 10]))
    }

    @Test func fiber() {
        #expect(FiberGoal.grams(kcal: 1800) == 25)
        #expect(FiberGoal.grams(kcal: 1200) == 20)
    }
}

@Suite struct WeekSummaryTests {
    @Test func averagesOnlyLoggedDays() {
        let data: [String: Nutrients] = [
            "d1": [.kcal: 1700, .protein: 140], "d2": [.kcal: 2300, .protein: 100], "d3": [.kcal: 300],
        ]
        let w = WeekSummary.compute(days: ["d1", "d2", "d3", "d4"], totals: { data[$0] ?? [:] }, kcalGoal: { _ in 1722 }, proteinGoal: 141)
        #expect(w.loggedDays == 2)
        #expect(w.avgKcal == 2000)
        #expect(w.kcalOnTarget == 1)
        #expect(w.proteinOnTarget == 1)
    }
}
