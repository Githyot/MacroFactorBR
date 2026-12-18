import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct FoodPortionsTests {
    func food(_ name: String) -> Food { FoodDatabase.builtIn.first { $0.name == name }! }

    @Test func householdMeasures() {
        #expect(FoodPortions.portions(for: food("Ovo, de galinha, inteiro, cozido/10minutos")).first == FoodPortion("unidade", 50))
        #expect(FoodPortions.portions(for: food("Pão, trigo, francês")).first?.grams == 50)
        #expect(FoodPortions.portions(for: food("Feijão, carioca, cozido")).first?.name == "concha")
        #expect(FoodPortions.portions(for: food("Melancia, crua")).first?.name == "fatia")
        #expect(FoodPortions.portions(for: food("Mel, de abelha")).first?.name == "colher de sopa")
        #expect(FoodPortions.portions(for: food("Banana, prata, crua")).first?.grams == 70)
        #expect(FoodPortions.portions(for: food("Arroz, tipo 1, cozido")).suffix(2) == [.gram, .ounce])
        #expect(QuantityParser.parse("1 1/2") == 1.5)
        #expect(QuantityParser.parse("1,5") == 1.5)
        #expect(QuantityParser.parse("1/4") == 0.25)
        #expect(QuantityParser.parse("abc") == nil)
        // A porção do rótulo vem primeiro.
        var f = food("Iogurte, natural")
        f.servingGrams = 160; f.servingDescription = "pote"
        #expect(FoodPortions.portions(for: f).first == FoodPortion("pote", 160))
        #expect(food("Leite, de vaca, integral").per100g[.kcal] == 59)
        // Todo alimento da TACO tem pelo menos grama.
        #expect(FoodDatabase.builtIn.allSatisfy { !FoodPortions.portions(for: $0).isEmpty })
    }
}
