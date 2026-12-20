import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct FoodDecodingTests {
    /// Formato que o conector gravava: "sugar" em vez de "sugars" e data sem milissegundos.
    @Test func connectorFoodWithUnknownKeys() throws {
        let json = """
        {"a1": {"id": "a1", "name": "Croissant", "source": "manual", "kind": "food",
                "per100g": {"kcal": 406, "protein": 8.2, "carbs": 45.8, "fat": 21, "sugar": 11.3, "novoNutriente": 3},
                "servingGrams": 60, "createdAt": "2026-12-20T10:43:00Z"},
         "a2": {"id": "a2", "name": "Fonte nova", "source": "algoNovo", "per100g": {"kcal": "120"}}}
        """
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let foods = try d.decode([String: Food].self, from: Data(json.utf8))
        #expect(foods.count == 2)
        #expect(foods["a1"]?.per100g[.sugars] == 11.3)
        #expect(foods["a1"]?.per100g[.kcal] == 406)
        #expect(foods["a1"]?.servingGrams == 60)
        #expect(foods["a2"]?.source == .manual)
        #expect(foods["a2"]?.per100g[.kcal] == 120)
    }

    @Test func roundTripKeepsValues() throws {
        let f = Food(id: "x", name: "Arroz", source: .manual, per100g: [.kcal: 128, .sugars: 0.1], servingGrams: 150)
        let data = try JSONEncoder().encode(f)
        let back = try JSONDecoder().decode(Food.self, from: data)
        #expect(back.per100g == f.per100g)
        #expect(back.servingGrams == 150)
        #expect(back.name == "Arroz")
    }
}
