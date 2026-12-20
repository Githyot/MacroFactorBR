import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct MicronutrientTests {
    @Test func alimentoComChaveDesconhecidaNaoQuebra() throws {
        let json = #"{"id":"x","name":"Sardinha","source":"manual","per100g":{"kcal":208,"protein":25,"phosphorus":578,"epaDha":0.9,"vitaminZ":3}}"#
        let food = try JSONDecoder().decode(Food.self, from: Data(json.utf8))
        #expect(food.per100g[.protein] == 25)
        #expect(food.per100g[.phosphorus] == 578)
        #expect(food.per100g[.epaDha] == 0.9)
        #expect(food.per100g.count == 4)
    }

    @Test func suplementoComMicrosNovos() throws {
        let json = #"{"id":"s","name":"Óleo de peixe","kind":"suplemento","dose":1,"unit":"cápsula","timesPerDay":1,"createdAt":"2026-12-20T00:00:00Z","nutrients":{"epaDha":0.5,"futuro":1}}"#
        let s = try JSONDecoder().decode(Supplement.self, from: Data(json.utf8))
        #expect(s.nutrients == [.epaDha: 0.5])
        let back = try JSONDecoder().decode(Supplement.self, from: JSONEncoder().encode(s))
        #expect(back.nutrients == [.epaDha: 0.5])
    }

    @Test func unidadesEReferencias() {
        #expect(NutrientKey.selenium.unit == "µg")
        #expect(NutrientKey.thiamin.unit == "mg")
        #expect(NutrientKey.omega3.unit == "g")
        #expect(NutrientKey.folate.dailyReference == 400)
        #expect(NutrientKey.phosphorus.group == .micro)
    }

    @Test func tacoTrazFosforoEOmega() throws {
        let sardinha = FoodDatabase.builtIn.first { $0.name.hasPrefix("Sardinha, assada") }
        #expect((sardinha?.per100g[.phosphorus] ?? 0) > 400)
        #expect((sardinha?.per100g[.epaDha] ?? 0) > 0)
    }

    @Test func openFoodFactsConverteUnidades() {
        let d = OpenFoodFacts.draft(fromProduct: ["product_name": "Cereal", "nutriments": [
            "proteins_100g": 8.0, "carbohydrates_100g": 75.0, "fat_100g": 2.0, "energy-kcal_100g": 370.0,
            "vitamin-b9_100g": 0.0002, "vitamin-b6_100g": 0.0014, "omega-3-fat_100g": 0.3,
        ]], barcode: nil)
        #expect(d?.per100g[.folate] == 200)
        #expect(d?.per100g[.vitaminB6] == 1.4)
        #expect(d?.per100g[.omega3] == 0.3)
    }

    @Test func baseEmbutidaLeColunasDeMicros() {
        let tsv = "code\tname\tkcal\tprotein\tcarbs\tfat\tcalcium\tselenium\tepaDha\n789\tAtum\t120\t26\t0\t1\t10\t80\t0.2\n"
        let base = OfflineFoodBase(tsv: Data(tsv.utf8))
        let p = base.product(barcode: "789")
        #expect(p?.per100g[.selenium] == 80)
        #expect(p?.per100g[.epaDha] == 0.2)
        #expect(p?.per100g[.calcium] == 10)
    }
}
