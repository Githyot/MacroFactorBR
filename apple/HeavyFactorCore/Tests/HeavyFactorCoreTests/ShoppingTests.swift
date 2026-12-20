import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct ShoppingTests {
    static func food(_ id: String, _ name: String) -> Food {
        Food(id: id, name: name, source: .taco, per100g: [.kcal: 100])
    }

    static let foods: [String: Food] = Dictionary(uniqueKeysWithValues: [
        food("taco-488", "Ovo, de galinha, inteiro, cozido/10minutos"),
        food("taco-7", "Aveia, flocos, crua"),
        food("maca", "Maçã sem casca (Red ou verde), crua"),
        food("whey", "Whey Protein Concentrado"),
        food("leite", "Leite desnatado zero lactose"),
        food("taco-589", "Castanha-do-Brasil, crua"),
        food("taco-3", "Arroz, tipo 1, cozido"),
        food("taco-410", "Frango, peito, sem pele, grelhado"),
        food("taco-79", "Alface, lisa, crua"),
        food("taco-260", "Azeite, de oliva, extra virgem"),
        food("taco-88", "Batata, doce, cozida"),
        food("taco-377", "Carne, bovina, patinho, sem gordura, grelhado"),
        food("taco-318", "Sardinha, assada"),
    ].map { ($0.id, $0) })

    static func meal(_ id: String, _ items: [(String, Double)]) -> SavedMeal {
        SavedMeal(id: id, name: id, items: items.map { SavedMealItem(foodId: $0.0, grams: $0.1) })
    }

    static let meals: [String: SavedMeal] = [
        "cafe": meal("cafe", [("taco-488", 150), ("taco-7", 50), ("maca", 150), ("whey", 30), ("leite", 250), ("taco-589", 8)]),
        "almoco": meal("almoco", [("taco-3", 120), ("taco-410", 130), ("taco-79", 40), ("taco-260", 7)]),
        "jantar": meal("jantar", [("taco-88", 220), ("taco-377", 100), ("taco-79", 50)]),
        "sardinha": meal("sardinha", [("taco-88", 220), ("taco-318", 110), ("taco-79", 50)]),
    ]
    static let plan = [ShoppingPlanMeal(mealId: "cafe", times: 7), ShoppingPlanMeal(mealId: "almoco", times: 7),
                       ShoppingPlanMeal(mealId: "jantar", times: 5), ShoppingPlanMeal(mealId: "sardinha", times: 2)]

    @Test func namesAndSections() {
        #expect(Shopping.purchaseName("Frango, peito, sem pele, grelhado") == "Frango, peito, sem pele")
        #expect(Shopping.purchaseName("Ovo, de galinha, inteiro, cozido/10minutos") == "Ovo, de galinha, inteiro")
        #expect(Shopping.category("Whey Protein Concentrado") == .protein)
        #expect(Shopping.category("Leite desnatado") == .dairy)
        #expect(Shopping.category("Maçã sem casca") == .fruit)
        #expect(Shopping.category("Brócolis") == .veg)
        #expect(Shopping.category("Azeite, de oliva") == .pantry)
        #expect(Shopping.category("Salmão, grelhado") == .protein)
        #expect(Shopping.cookedYield("Arroz, tipo 1, cozido") == 2.8)
        #expect(Shopping.cookedYield("Aveia, flocos, crua") == nil)
        #expect(Shopping.key("Maçã sem casca (Red ou verde)") == "maca-sem-casca-red-ou-verde")
    }

    @Test func weekInRawWeight() {
        let items = Shopping.buildItems(plan: Self.plan, meals: Self.meals, foods: Self.foods)
        let by = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0) })
        #expect(by["Ovo, de galinha, inteiro"]?.amount == 21)
        #expect(by["Ovo, de galinha, inteiro"]?.unit == .un)
        #expect(by["Arroz, tipo 1"]?.amount == 300)
        #expect(by["Arroz, tipo 1"]?.cookedGrams == 840)
        #expect(by["Frango, peito, sem pele"]?.amount == 1.3)
        #expect(by["Frango, peito, sem pele"]?.unit == .kg)
        #expect(by["Carne, bovina, patinho, sem gordura"]?.amount == 770)
        #expect(by["Sardinha"]?.amount == 280)
        #expect(by["Batata, doce"]?.amount == 1.7)
        #expect(by["Alface, lisa"]?.amount == 630)
        #expect(by["Leite desnatado zero lactose"]?.amount == 2)
        #expect(by["Leite desnatado zero lactose"]?.unit == .liter)
        #expect(by["Castanha-do-Brasil"]?.amount == 60)
        #expect(items.first?.category == .protein)
    }

    @Test func regenerateKeepsManualCheckedAndPrices() {
        var list = Shopping.regenerate(nil, plan: Self.plan, meals: Self.meals, foods: Self.foods, startDate: "2026-12-20")
        list.items["m1"] = ShoppingListItem(id: "m1", name: "Sal", amount: 1, unit: .kg, category: .pantry, manual: true)
        list.items["gen-arroz-tipo-1"]?.checked = true
        list.items["gen-arroz-tipo-1"]?.priceBrl = 6.5
        let plan = Self.plan.map { ShoppingPlanMeal(mealId: $0.mealId, times: $0.mealId == "sardinha" ? 0 : $0.times) }
        list = Shopping.regenerate(list, plan: plan, meals: Self.meals, foods: Self.foods, startDate: "2026-12-27")
        #expect(list.startDate == "2026-12-20")
        #expect(list.items["m1"] != nil)
        #expect(list.items["gen-arroz-tipo-1"]?.checked == true)
        #expect(list.items["gen-arroz-tipo-1"]?.priceBrl == 6.5)
        #expect(list.items["gen-sardinha"] == nil)
        #expect(list.plan.count == 3)
    }

    @Test func pricesAndHistory() {
        #expect(Shopping.unitPrice(ShoppingListItem(name: "x", amount: 300, unit: .g, category: .grains, priceBrl: 6)) == UnitPrice(value: 20, per: "kg"))
        #expect(Shopping.formatBrl(1234.5) == "R$ 1.234,50")
        #expect(Shopping.formatAmount(1.3, .kg) == "1,3 kg")
        var list = Shopping.regenerate(nil, plan: Self.plan, meals: Self.meals, foods: Self.foods, startDate: "2026-12-13")
        list.items["gen-arroz-tipo-1"]?.priceBrl = 6
        list.items["gen-sardinha"]?.priceBrl = 14
        #expect(Shopping.total(list.items.values) == 20)
        let (week, next) = Shopping.closeWeek(list, closedAt: "2026-12-20", id: "w1")
        #expect(week.totalBrl == 20)
        #expect(next.items.isEmpty)
        var now = Shopping.regenerate(next, plan: next.plan, meals: Self.meals, foods: Self.foods, startDate: "2026-12-20")
        now.items["gen-arroz-tipo-1"]?.priceBrl = 6.6
        let change = Shopping.priceChange([week], item: now.items["gen-arroz-tipo-1"]!)
        #expect(change?.previous == 20)
        #expect(change?.changePct == 10)
    }

    @Test func sameJsonAsExpo() throws {
        let json = #"{"startDate":"2026-12-20","plan":[{"mealId":"a","times":7}],"items":{"gen-arroz":{"id":"gen-arroz","name":"Arroz","amount":0.3,"unit":"kg","category":"grains","checked":true,"priceBrl":6.5,"cookedGrams":840,"foodIds":["taco-3"]},"m1":{"id":"m1","name":"Leite","amount":2,"unit":"L","category":"dairy","checked":false,"manual":true}}}"#
        let list = try JSONDecoder().decode(ShoppingList.self, from: Data(json.utf8))
        #expect(list.items["m1"]?.unit == .liter)
        #expect(list.items["gen-arroz"]?.priceBrl == 6.5)
    }

    @Test func mergeItemsByIdWithClaude() {
        let base = ShoppingList(startDate: "2026-12-20", items: ["a": ShoppingListItem(id: "a", name: "A", amount: 1, unit: .un, category: .other)])
        var local = base
        local.items["a"]?.checked = true
        var remote = base
        remote.items["b"] = ShoppingListItem(id: "b", name: "B", amount: 1, unit: .un, category: .other, manual: true)
        let m = Shopping.merged(base: base, hasBase: true, local: local, remote: remote)
        #expect(m?.items["a"]?.checked == true)
        #expect(m?.items["b"] != nil)
    }
}
