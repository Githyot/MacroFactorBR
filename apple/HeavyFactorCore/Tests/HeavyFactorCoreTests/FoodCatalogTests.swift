import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct FoodCatalogTests {
    let json = """
    [{"id":"off-7898080640611","source":"off","barcode":"7898080640611","name":"Leite UHT integral","brand":"Italac",
      "category":null,"per100g":{"kcal":59,"protein":3.1,"carbs":4.8,"fat":3,"sodium":55,"inventado":1},
      "serving_grams":200,"serving_description":"1 copo (200 ml)","liquid":true,"status":"verified"},
     {"id":"shared-abc","source":"shared","barcode":"07891000000001","name":"Whey","brand":null,"category":null,
      "per100g":{"kcal":390,"protein":90,"carbs":6.7,"fat":0},"serving_grams":null,"serving_description":null,
      "liquid":false,"status":"pending"},
     {"id":"shared-ruim","source":"shared","barcode":"1","name":"Errado","brand":null,"category":null,
      "per100g":{"kcal":1},"serving_grams":null,"serving_description":null,"liquid":false,"status":"rejected"},
     {"id":"taco-1","source":"taco","barcode":null,"name":"Arroz","brand":null,"category":"Cereais",
      "per100g":{"kcal":124,"protein":2.6,"carbs":25.8,"fat":1},"serving_grams":null,"serving_description":null,
      "liquid":false,"status":"verified"}]
    """

    @Test func decodificaIgnorandoChaveDesconhecidaERejeitados() throws {
        let hits = try FoodCatalog.decode(Data(json.utf8))
        #expect(hits.map(\.id) == ["off-7898080640611", "shared-abc", "taco-1"])
        let leite = hits[0]
        #expect(leite.per100g == [.kcal: 59, .protein: 3.1, .carbs: 4.8, .fat: 3, .sodium: 55])
        #expect(leite.draft.servingGrams == 200)
        #expect(leite.foodSource == .openfoodfacts)
        #expect(hits[1].foodSource == .shared)
        #expect(hits[1].sourceLabel == "Comunidade (a conferir)")
    }

    @Test func juntaComABaseEmbutidaSemRepetirCodigo() throws {
        let hits = try FoodCatalog.decode(Data(json.utf8))
        let local = [FoodDraft(name: "Leite Italac (embutido)", barcode: "7898080640611"),
                     FoodDraft(name: "Whey velho", barcode: "7891000000001")]
        let merged = FoodCatalog.merge(local: local, online: hits)
        // rótulo da comunidade primeiro (ganha do embutido com o mesmo código), TACO fora
        #expect(merged.map(\.name) == ["Whey", "Leite Italac (embutido)"])
    }
}

@Suite struct WholeFruitTests {
    @Test func frutaPesadaInteiraDescontaACasca() {
        let banana = Food(name: "Banana, prata, crua", source: .taco, per100g: [.kcal: 98])
        #expect(FoodPortions.edibleFraction(for: banana) == 0.71)
        let p = FoodPortions.portions(for: banana)
        #expect(p.contains(FoodPortion(FoodPortions.wholeFruitName, 0.71)))
        #expect(FoodPortions.edibleFraction(for: Food(name: "Maçã, Fuji, com casca, crua", source: .taco, per100g: [:])) == 0.9)
        #expect(FoodPortions.edibleFraction(for: Food(name: "Banana, maçã, crua", source: .taco, per100g: [:])) == 0.71)
    }

    @Test func processadosEOutrosNaoTem() {
        for n in ["Banana, doce em barra", "Laranja, pêra, suco", "Abacaxi, polpa, congelada", "Mamão, doce em calda, drenado", "Arroz, tipo 1, cozido", "Maca peruana em pó"] {
            #expect(FoodPortions.edibleFraction(for: Food(name: n, source: .taco, per100g: [:])) == nil, "\(n)")
        }
    }
}

@Suite struct FoodTipsTests {
    func ids(_ name: String, _ category: String? = nil) -> [String] {
        FoodTips.tips(for: Food(name: name, source: .taco, category: category, per100g: [:])).map(\.id)
    }

    @Test func mesmasRegrasDoExpo() {
        #expect(FoodTips.all.count >= 8)
        #expect(ids("Alface, crespa, crua", "Verduras, hortaliças e derivados") == ["hortifruti-limpeza", "hortifruti-armazenamento"])
        #expect(ids("Banana prata") == ["hortifruti-limpeza", "hortifruti-armazenamento"])
        #expect(ids("Laranja, pêra, suco", "Frutas e derivados") == [])
        #expect(ids("Arroz, integral, cozido", "Cereais e derivados") == ["arroz-arsenio"])
        #expect(ids("Feijão, carioca, cru", "Leguminosas e derivados") == ["feijao-gases", "feijao-cozimento"])
        #expect(ids("Batata, doce, crua", "Verduras, hortaliças e derivados").contains("batata-verde") == false)
        #expect(ids("Mandioca, cozida", "Verduras, hortaliças e derivados") == ["mandioca-cozida"])
        #expect(ids("Maçã, Fuji, com casca, crua", "Frutas e derivados").contains("maca-casca"))
    }
}
