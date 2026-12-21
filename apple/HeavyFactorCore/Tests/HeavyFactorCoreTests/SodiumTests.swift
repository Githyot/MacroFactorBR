import Testing
@testable import HeavyFactorCore

@Suite struct SodiumTests {
    let foods: [String: Food] = [
        "pao": Food(id: "pao", name: "pao", source: .manual, per100g: [.kcal: 300, .sodium: 648]),
        "presunto": Food(id: "presunto", name: "presunto", source: .manual, per100g: [.kcal: 94, .sodium: 1039]),
        "arroz": Food(id: "arroz", name: "arroz", source: .manual, per100g: [.kcal: 128, .sodium: 1]),
        "rotulo": Food(id: "rotulo", name: "rotulo", source: .manual, per100g: [.kcal: 200]),
        "agua": Food(id: "agua", name: "agua", source: .manual, per100g: [.kcal: 0]),
    ]

    func entry(_ id: String, _ g: Double) -> DiaryEntry { DiaryEntry(date: "2026-12-21", meal: .lunch, foodId: id, grams: g) }

    @Test func sumsConvertsAndSortsSources() {
        let d = Sodium.day([entry("pao", 100), entry("presunto", 50), entry("arroz", 200), entry("pao", 50)], foods: foods, limit: 2000)
        #expect(abs(d.mg - (648 * 1.5 + 519.5 + 2)) < 0.001)
        #expect(abs(d.saltG - d.mg * 2.5 / 1000) < 0.001)
        #expect(d.sources.map(\.foodId) == ["pao", "presunto", "arroz"])
        #expect(abs(d.sources[0].mg - 972) < 0.001)
        #expect(d.status == .ok)
    }

    @Test func flagsFoodsWithoutSodiumButNotWater() {
        let d = Sodium.day([entry("rotulo", 80), entry("agua", 500), entry("arroz", 100)], foods: foods)
        #expect(d.missing == [Sodium.Missing(foodId: "rotulo", name: "rotulo", grams: 80)])
        #expect(d.limitMg == 2000)
    }

    @Test func overLimitWithSupplements() {
        let d = Sodium.day([entry("presunto", 200)], foods: foods, limit: 1500, fromSupplementsMg: 100)
        #expect(abs(d.mg - 2178) < 0.001)
        #expect(d.status == .over)
        #expect(d.leftMg == 0)
    }

    @Test func limits() {
        #expect(Sodium.limit(2300) == 2300)
        #expect(Sodium.limit(200) == 2000)
        #expect(Sodium.limit(nil) == 2000)
        #expect(Sodium.saltGrams(2000) == 5)
        #expect(Sodium.status(1500, limit: 2000) == .near)
        #expect(Sodium.status(1000, limit: 2000) == .ok)
    }
}
