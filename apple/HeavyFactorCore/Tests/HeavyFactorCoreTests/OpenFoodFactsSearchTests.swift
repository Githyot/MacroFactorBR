import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct OpenFoodFactsSearchTests {
    @Test func decodesSearch() throws {
        let json = """
        {"count":3,"products":[
          {"code":"7894900031515","product_name":"Fanta Laranja","brands":"Fanta,Coca-Cola","serving_size":"350 ml","serving_quantity":350,
           "nutriments":{"energy-kcal_100g":39,"carbohydrates_100g":9.7,"sugars_100g":9.7,"proteins_100g":0,"fat_100g":0,"sodium_100g":0.011}},
          {"code":"7894900031515","product_name":"Fanta Laranja (repetido)","nutriments":{"carbohydrates_100g":9.7}},
          {"code":"789","product_name":"Sem tabela","nutriments":{}}
        ]}
        """
        let r = OpenFoodFacts.decodeSearch(Data(json.utf8))
        #expect(r.count == 1)
        #expect(r[0].name == "Fanta Laranja" && r[0].brand == "Fanta" && r[0].barcode == "7894900031515")
        #expect(r[0].per100g[.kcal] == 39 && r[0].per100g[.sodium] == 11 && r[0].servingGrams == 350)
        let url = try #require(OpenFoodFacts.searchURL("bolacha fini", brazil: true))
        #expect(url.host == "br.openfoodfacts.org")
        #expect(url.absoluteString.contains("search_terms=bolacha%20fini"))
    }
}
