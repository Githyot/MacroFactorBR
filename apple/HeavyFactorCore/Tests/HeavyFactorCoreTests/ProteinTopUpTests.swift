import Foundation
import Testing
@testable import HeavyFactorCore

/// Mesmos casos de src/domain/__tests__/proteinTopUp.test.ts.
@Suite struct ProteinTopUpTests {
    let isolado = Food(id: "iso", name: "Whey Protein Isolado Sabor Natural", brand: "Growth Supplements", source: .label,
                       per100g: [.protein: 90, .kcal: 390])
    let swift = Food(id: "swift", name: "Whey Protein Concentrado", brand: "Swift", source: .label, per100g: [.protein: 70, .kcal: 370])
    let bebida = Food(id: "bebida", name: "Whey Fit Sabor Cappuccino", source: .openfoodfacts, per100g: [.protein: 6, .kcal: 54])
    let frango = Food(id: "frango", name: "Frango grelhado", source: .taco, per100g: [.protein: 32, .kcal: 159])

    @Test func noSuggestionWhenMetOrSmall() {
        #expect(ProteinTopUp.suggest(eatenProtein: 160, eatenKcal: 1700, targetProtein: 157, targetKcal: 1710, whey: isolado).status == .met)
        let small = ProteinTopUp.suggest(eatenProtein: 148, eatenKcal: 1600, targetProtein: 157, targetKcal: 1710, whey: isolado)
        #expect(small.status == .small && small.gap == 9)
    }

    @Test func roundsToHalfScoopsWithImpact() {
        let r = ProteinTopUp.suggest(eatenProtein: 132, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: isolado)
        #expect(r.status == .suggest && r.gap == 25 && r.grams == 30 && r.label == "1 dose (30 g)")
        #expect(r.protein == 27 && r.kcal == 117 && r.kcalAfter == 1617 && !r.overKcal && r.remainingGap == 0)
        let half = ProteinTopUp.suggest(eatenProtein: 145, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: isolado)
        #expect(half.grams == 15 && half.label == "meia dose (15 g)")
        let over = ProteinTopUp.suggest(eatenProtein: 130, eatenKcal: 1650, targetProtein: 157, targetKcal: 1710, whey: isolado)
        #expect(over.overKcal)
    }

    @Test func capAndFarBelow() {
        #expect(ProteinTopUp.maxDose(proteinPer100g: 90) == 45)
        #expect(ProteinTopUp.maxDose(proteinPer100g: 70) == 60)
        let r = ProteinTopUp.suggest(eatenProtein: 90, eatenKcal: 1200, targetProtein: 157, targetKcal: 1710, whey: isolado)
        #expect(r.status == .farBelow && r.gap == 67 && r.grams == 45 && r.protein == 40.5 && r.remainingGap == 26.5)
        let c = ProteinTopUp.suggest(eatenProtein: 132, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: swift)
        #expect(c.grams == 30 && c.protein == 21 && c.remainingGap == 4)
        #expect(ProteinTopUp.suggest(eatenProtein: 100, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: nil).status == .noWhey)
        #expect(ProteinTopUp.doseLabel(45) == "1 dose e meia (45 g)")
        #expect(ProteinTopUp.doseLabel(60) == "2 doses (60 g)")
    }

    @Test func choosingWhey() {
        let all = [isolado, swift, bebida, frango]
        #expect(ProteinTopUp.options(all, customIds: ["swift"]).map(\.id) == ["swift", "iso"])
        #expect(ProteinTopUp.options(all).map(\.id) == ["iso", "swift"])
        let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        var s = ProteinTopUpSettings()
        #expect(ProteinTopUp.pickWhey(s, foods: byId)?.id == "iso")
        s.foodId = "swift"
        #expect(ProteinTopUp.pickWhey(s, foods: byId)?.id == "swift")
        #expect(FoodDatabase.builtIn.contains { ProteinTopUp.isWheyPowder($0) })
    }

    @Test func dueTimeAndDismiss() {
        let today = "2026-12-20"
        var s = ProteinTopUpSettings()
        #expect(!ProteinTopUp.isDue(s, day: today, today: today, nowMinutes: 19 * 60, meals: []))
        #expect(ProteinTopUp.isDue(s, day: today, today: today, nowMinutes: 20 * 60, meals: []))
        #expect(ProteinTopUp.isDue(s, day: today, today: today, nowMinutes: 13 * 60, meals: [.dinner]))
        #expect(!ProteinTopUp.isDue(s, day: "2026-12-19", today: today, nowMinutes: 21 * 60, meals: []))
        s.dismiss(today)
        #expect(!ProteinTopUp.isDue(s, day: today, today: today, nowMinutes: 21 * 60, meals: []))
        for d in 1...20 { s.dismiss(String(format: "2026-11-%02d", d)) }
        #expect(s.dismissed.count == 14 && s.dismissed.last == today)
    }

    @Test func decodesWhatTheConnectorWrites() throws {
        let json = #"{"foodId":"generico-whey-isolado","checkTime":"11:30","minGapG":12,"dismissed":["2026-12-18"]}"#
        let s = try JSONDecoder().decode(ProteinTopUpSettings.self, from: Data(json.utf8))
        #expect(s.enabled && s.foodId == "generico-whey-isolado" && s.checkTime == "11:30" && s.minGapG == 12 && s.dismissed == ["2026-12-18"])
        let bad = try JSONDecoder().decode(ProteinTopUpSettings.self, from: Data(#"{"checkTime":"25:00","minGapG":-3}"#.utf8))
        #expect(bad.checkTime == "20:00" && bad.minGapG == 10)
    }
}
