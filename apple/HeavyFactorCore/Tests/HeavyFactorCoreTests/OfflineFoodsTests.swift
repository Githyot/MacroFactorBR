import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct OfflineFoodsTests {
    func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name)"))
    }

    @Test func gunzipMatchesTSV() throws {
        let gz = try fixture("off-br-sample.tsv.gz")
        let tsv = try fixture("off-br-sample.tsv")
        #expect(OfflineFoodBase.gzipSize(gz) == tsv.count)
        #expect(try OfflineFoodBase.gunzip(gz) == tsv)
    }

    @Test func searchAndBarcode() throws {
        let base = OfflineFoodBase(tsv: try fixture("off-br-sample.tsv"))
        #expect(base.products.count == 3)
        #expect(base.search("fanta").first?.name == "Fanta Laranja")
        #expect(base.search("biscoitos fini").first?.brand == "Fini")
        #expect(base.search("bolacha chocolate").first?.name == "Biscoito Recheado Chocolate")
        #expect(base.search("lasanha").first?.per100g[.sodium] == 400)
        let fanta = try #require(base.product(barcode: "7894900011517"))
        #expect(fanta.per100g[.carbs] == 10)
        #expect(fanta.draft.servingGrams == 200)
        // kcal ausente vira Atwater
        #expect((base.search("lasanha").first?.per100g[.kcal] ?? 0) > 0)
        // UPC-A de 12 dígitos acha o EAN-13 com zero na frente
        #expect(base.product(barcode: "012345678905")?.name == "Lasanha Bolonhesa")
        #expect(base.search("xyz").isEmpty)
    }

    @Test func bundledBaseLoadsIfPresent() throws {
        guard let url = OfflineFoodBase.bundledURL else { return }
        let base = OfflineFoodBase(tsv: try OfflineFoodBase.gunzip(try Data(contentsOf: url)))
        #expect(base.products.count > 1000)
        #expect(!base.search("fanta").isEmpty)
    }
}
