import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct SavedMealsTests {
    let rice = Food(id: "rice", name: "Arroz, tipo 1, cozido", source: .taco, per100g: [.kcal: 128, .protein: 2.5, .carbs: 28])
    let chicken = Food(id: "chicken", name: "Frango, peito, grelhado", source: .taco, per100g: [.kcal: 159, .protein: 32, .fat: 2.5])

    @Test func combo() {
        let foods = ["rice": rice, "chicken": chicken]
        let m = SavedMeal(name: "Arroz e frango", items: [
            SavedMealItem(foodId: "rice", grams: 150, portion: "colher de servir", quantity: 3),
            SavedMealItem(foodId: "chicken", grams: 120),
        ], meal: .lunch)
        #expect(m.totalGrams == 270)
        let t = m.totals(foods)
        #expect(abs((t[.kcal] ?? 0) - (192 + 190.8)) < 0.01)
        #expect(abs((m.totals(foods, scale: 0.5)[.protein] ?? 0) - (1.875 + 19.2)) < 0.01)

        let e = m.entries(date: "2026-12-18", meal: .dinner, scale: 1.5)
        #expect(e.count == 2)
        #expect(e[0].grams == 225 && e[0].quantity == 4.5 && e[0].portion == "colher de servir" && e[0].meal == .dinner)
        #expect(e[1].grams == 180 && e[1].quantity == nil)
        #expect(Set(e.map(\.id)).count == 2)

        let snack = SavedMeal(name: "Iogurte com whey", items: [], meal: .snack, createdAt: Date(timeIntervalSince1970: 10))
        #expect(SavedMeal.sorted([snack, m], for: .snack).first?.id == snack.id)
        #expect(SavedMeal.sorted([snack, m], for: .lunch).first?.id == m.id)
        #expect(SavedMeal.search([snack, m], query: "frangó", foods: foods).map(\.id) == [m.id])
        #expect(SavedMeal.search([snack, m], query: "whey", foods: foods).map(\.id) == [snack.id])
    }
}
