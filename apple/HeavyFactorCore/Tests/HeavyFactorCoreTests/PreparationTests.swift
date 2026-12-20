import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct PreparationTests {
    let sweetRaw = Food(id: "taco-89", name: "Batata, doce, crua", source: .taco, per100g: [.kcal: 118, .carbs: 28.2])
    let sweetBoiled = Food(id: "taco-88", name: "Batata, doce, cozida", source: .taco, per100g: [.kcal: 77])
    let groundBeef = Food(id: "taco-327", name: "Carne, bovina, acém, moído, cru", source: .taco, per100g: [.kcal: 137])
    let patinho = Food(id: "taco-377", name: "Carne, bovina, patinho, sem gordura, grelhado", source: .taco, per100g: [.kcal: 219])
    let rice = Food(id: "taco-3", name: "Arroz, tipo 1, cozido", source: .taco, per100g: [.kcal: 128])
    let bread = Food(id: "taco-53", name: "Pão, trigo, francês", source: .taco, per100g: [.kcal: 300])

    @Test func basePreparation() {
        #expect(Preparation.base(of: sweetRaw) == .raw)
        #expect(Preparation.base(of: sweetBoiled) == .boiled)
        #expect(Preparation.base(of: patinho) == .grilled)
    }

    @Test func airfryerDefault() {
        // 150 g prontos na airfryer = 214 g crus (fator padrão 0,70).
        #expect(abs((Preparation.referenceGrams(sweetRaw, .roasted, grams: 150) ?? 0) - 214.3) < 0.05)
        #expect(Preparation.portions(for: sweetRaw).map(\.name) == ["g pronto – airfryer/assado"])
    }

    @Test func measuredFactorWins() {
        #expect(Preparation.measuredFactor(raw: 1000, cooked: 700) == 0.7)
        #expect((Preparation.referenceGrams(groundBeef, .grilled, grams: 150, measured: ["grilled": 0.7]) ?? 0).rounded() == 214)
        #expect(Preparation.referenceGrams(groundBeef, .grilled, grams: 100, measured: ["grilled": 0.5]) == 200)
        #expect(Preparation.options(for: groundBeef, measured: ["grilled": 0.5]).first { $0.prep == .grilled }?.measured == true)
    }

    @Test func startsFromRegisteredState() {
        #expect(abs((Preparation.referenceGrams(sweetBoiled, .roasted, grams: 150) ?? 0) - 214.3) < 0.05)
        #expect(Preparation.referenceGrams(patinho, .grilled, grams: 100) == 100)
        #expect(Preparation.referenceGrams(patinho, .raw, grams: 100) == 70)
        #expect(Preparation.portions(for: patinho).map(\.name) == ["g cru"])
        #expect(Preparation.referenceGrams(rice, .raw, grams: 100) == 280)
    }

    @Test func notForProcessedOrRecipes() {
        #expect(Preparation.options(for: bread).isEmpty)
        var dish = sweetRaw
        dish.kind = .recipe
        #expect(Preparation.portions(for: dish).isEmpty)
        #expect(Preparation.from(portionName: "g pronto – airfryer/assado") == .roasted)
        #expect(Preparation.from(portionName: "g cru") == .raw)
        #expect(Preparation.from(portionName: "unidade") == nil)
    }
}

@Suite struct BatchMealTests {
    let sweetRaw = Food(id: "sweet", name: "Batata, doce, crua", source: .taco, per100g: [.kcal: 118, .carbs: 28.2])

    @Test func batchWithFinalWeight() throws {
        let m = SavedMeal(name: "Batata-doce airfryer", items: [SavedMealItem(foodId: "sweet", grams: 1800)],
                          cookedWeight: 1260, servings: 8)
        #expect(m.isBatch)
        #expect(m.servingWeight == 157.5)
        // 1 porção = 225 g crus.
        let one = m.entries(date: "2026-12-20", meal: .lunch, scale: m.scale(forServings: 1))
        #expect(one[0].grams == 225)
        #expect(one[0].note == "225 g cru · lote Batata-doce airfryer" && one[0].portion == nil)
        // 157 g prontos somam o mesmo que 224,3 g crus.
        let byWeight = m.entries(date: "2026-12-20", meal: .lunch, scale: m.scale(forCookedGrams: 157))
        #expect(abs(byWeight[0].grams - 224.3) < 0.05)
        let per100 = m.per100gCooked(["sweet": sweetRaw])
        #expect(abs((per100[.kcal] ?? 0) - 118 * 1800 / 1260) < 0.01)
        // Editar o peso final recalcula o que for registrado depois.
        var edited = m
        edited.cookedWeight = 1200
        #expect(abs(edited.scale(forCookedGrams: 150) - 0.125) < 1e-9)
    }

    @Test func withoutFinalWeightUsesRawSum() throws {
        let m = SavedMeal(name: "Lote", items: [SavedMealItem(foodId: "sweet", grams: 1000)], servings: 4)
        #expect(m.finalWeight == 1000)
        #expect(m.servingWeight == 250)
        #expect(!SavedMeal(name: "Prato", items: []).isBatch)
        // O JSON de um prato antigo (sem lote) continua legível.
        let json = #"{"id":"a","name":"Prato","items":[],"createdAt":"2026-12-20T10:00:00Z"}"#
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let old = try d.decode(SavedMeal.self, from: Data(json.utf8))
        #expect(old.cookedWeight == nil && old.servings == nil)
    }
}
