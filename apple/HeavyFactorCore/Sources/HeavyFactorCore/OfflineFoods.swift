import Foundation

/// Produtos vendidos no Brasil, recortados da Open Food Facts e levados dentro do app
/// (Resources/off-br.tsv.gz, gerado por scripts/off/build_br.py). Busca e código de barras sem internet.
///
/// Dados © Open Food Facts contributors, licença ODbL 1.0.
public final class OfflineFoodBase: @unchecked Sendable {
    public struct Product: Sendable, Equatable {
        public var code: String
        public var name: String
        public var brand: String?
        public var serving: String?
        public var servingGrams: Double?
        public var per100g: Nutrients

        public var draft: FoodDraft {
            FoodDraft(name: name, brand: brand, barcode: code, per100g: per100g,
                      servingGrams: servingGrams, servingDescription: serving)
        }
    }

    public static let attribution = "Produtos: © colaboradores da Open Food Facts, licença ODbL 1.0 (openfoodfacts.org)."

    public let products: [Product]
    private let byCode: [String: Int]
    private let hay: [String]
    private let names: [String]

    static let columns: [(String, NutrientKey)] = [
        ("kcal", .kcal), ("protein", .protein), ("carbs", .carbs), ("sugars", .sugars),
        ("added_sugars", .addedSugars), ("fat", .fat), ("sat_fat", .saturatedFat),
        ("trans_fat", .transFat), ("fiber", .fiber), ("sodium_mg", .sodium),
    ]

    /// Lê o TSV (já descompactado). A ordem das linhas é a de popularidade.
    public init(tsv: Data) {
        var products: [Product] = []
        var byCode: [String: Int] = [:]
        var hay: [String] = []
        var names: [String] = []
        let text = String(decoding: tsv, as: UTF8.self)
        var header: [String: Int] = [:]
        // Micronutrientes vêm em colunas com o nome da chave do app (calcium, vitaminB6, omega3…).
        var micros: [(String, NutrientKey)] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if header.isEmpty {
                for (i, k) in f.enumerated() { header[k] = i }
                micros = f.compactMap { k in
                    NutrientKey(rawValue: k).flatMap { $0.group == .micro || $0 == .omega3 || $0 == .epaDha || $0 == .omega6 ? (k, $0) : nil }
                }
                continue
            }
            func col(_ k: String) -> String? {
                guard let i = header[k], i < f.count, !f[i].isEmpty else { return nil }
                return f[i]
            }
            guard let code = col("code"), let name = col("name") else { continue }
            var n: Nutrients = [:]
            for (k, key) in Self.columns + micros { if let v = col(k).flatMap(Double.init) { n[key] = v } }
            if n[.kcal] == nil, n[.protein] != nil || n[.carbs] != nil { n[.kcal] = n.atwaterKcal.rounded() }
            let p = Product(code: code, name: name, brand: col("brand"), serving: col("serving"),
                            servingGrams: col("serving_g").flatMap(Double.init), per100g: n)
            if byCode[code] == nil { byCode[code] = products.count }
            products.append(p)
            let nn = FoodSearch.normalize(name)
            names.append(nn)
            hay.append("\(nn) \(FoodSearch.normalize(p.brand ?? ""))")
        }
        self.products = products
        self.byCode = byCode
        self.hay = hay
        self.names = names
    }

    public func product(barcode: String) -> Product? {
        let digits = barcode.filter(\.isNumber)
        if let i = byCode[digits] { return products[i] }
        // EAN-13 com zero na frente = UPC-A de 12 dígitos, e vice-versa.
        if digits.count == 13, digits.hasPrefix("0"), let i = byCode[String(digits.dropFirst())] { return products[i] }
        if digits.count == 12, let i = byCode["0" + digits] { return products[i] }
        return nil
    }

    /// Todas as palavras precisam aparecer no nome ou na marca. Mais vendidos primeiro,
    /// com quem começa pela busca na frente.
    public func search(_ query: String, limit: Int = 40) -> [Product] {
        let q = FoodSearch.normalize(query)
        guard q.count >= 2 else { return [] }
        if q.allSatisfy(\.isNumber), let p = product(barcode: q) { return [p] }
        let terms = q.split(separator: " ").map { FoodSearch.expand(FoodSearch.singular(String($0))).map(FoodSearch.stem) }
        var scored: [(Int, Int)] = []
        for i in hay.indices {
            let h = hay[i]
            guard terms.allSatisfy({ alts in alts.contains { h.contains($0) } }) else { continue }
            var score = i
            // Código de barras brasileiro (789/790) antes dos importados.
            let code = products[i].code
            if code.hasPrefix("789") || code.hasPrefix("790") { score -= 20_000 }
            if terms[0].contains(where: { names[i].hasPrefix($0) }) { score -= 1_000_000 }
            scored.append((i, score))
            if scored.count > 5000 { break }
        }
        return scored.sorted { $0.1 < $1.1 }.prefix(limit).map { products[$0.0] }
    }

    // MARK: - gzip

    /// Os dados DEFLATE dentro de um arquivo .gz (pula o cabeçalho e o rodapé).
    public static func deflatePayload(_ gz: Data) -> Data? {
        let b = [UInt8](gz.prefix(1024))
        guard b.count > 18, b[0] == 0x1f, b[1] == 0x8b, b[2] == 8 else { return nil }
        let flags = b[3]
        var i = 10
        if flags & 4 != 0 {
            guard i + 2 <= b.count else { return nil }
            i += 2 + (Int(b[i]) | Int(b[i + 1]) << 8)
        }
        if flags & 8 != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if flags & 16 != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if flags & 2 != 0 { i += 2 }
        guard i < gz.count - 8 else { return nil }
        let start = gz.startIndex + i
        return gz.subdata(in: start..<(gz.endIndex - 8))
    }

    /// Tamanho descompactado guardado no rodapé do .gz.
    public static func gzipSize(_ gz: Data) -> Int {
        guard gz.count >= 4 else { return 0 }
        let t = [UInt8](gz.suffix(4))
        return Int(t[0]) | Int(t[1]) << 8 | Int(t[2]) << 16 | Int(t[3]) << 24
    }

    /// Descompacta em Swift puro (usado nos testes; no iPhone o app usa o Compression da Apple, mais rápido).
    public static func gunzip(_ gz: Data) throws -> Data {
        guard let payload = deflatePayload(gz) else { throw XLSXReadError.corrupt("gzip") }
        return Data(try Inflate.inflate([UInt8](payload), expectedSize: gzipSize(gz)))
    }

    /// No iPhone usa o descompactador da Apple; no Linux dos testes, o nosso.
    public static func decompress(_ gz: Data) throws -> Data {
        #if canImport(Darwin)
        if let payload = deflatePayload(gz), let d = try? (payload as NSData).decompressed(using: .zlib) as Data {
            return d
        }
        #endif
        return try gunzip(gz)
    }

    /// O arquivo que vai dentro do app.
    public static var bundledURL: URL? { Bundle.module.url(forResource: "off-br.tsv", withExtension: "gz") }

    /// Base embutida, carregada uma vez só e fora da thread principal. nil se o app foi compilado sem ela.
    public static func shared() async -> OfflineFoodBase? { await Loader.shared.base() }

    /// Começa a carregar em segundo plano (ao abrir a tela de adicionar alimento).
    public static func preload() { Task.detached(priority: .utility) { _ = await shared() } }

    private actor Loader {
        static let shared = Loader()
        private var task: Task<OfflineFoodBase?, Never>?

        func base() async -> OfflineFoodBase? {
            if let task { return await task.value }
            let t = Task.detached(priority: .userInitiated) { () -> OfflineFoodBase? in
                guard let url = OfflineFoodBase.bundledURL, let gz = try? Data(contentsOf: url),
                      let tsv = try? OfflineFoodBase.decompress(gz) else { return nil }
                return OfflineFoodBase(tsv: tsv)
            }
            task = t
            return await t.value
        }
    }
}
