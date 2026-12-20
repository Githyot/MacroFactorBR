import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Rascunho de alimento vindo do código de barras ou da foto da tabela, antes de salvar.
public struct FoodDraft: Equatable, Sendable {
    public var name: String
    public var brand: String?
    public var barcode: String?
    public var per100g: Nutrients
    public var servingGrams: Double?
    public var servingDescription: String?

    public init(name: String = "", brand: String? = nil, barcode: String? = nil, per100g: Nutrients = [:],
                servingGrams: Double? = nil, servingDescription: String? = nil) {
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.per100g = per100g
        self.servingGrams = servingGrams
        self.servingDescription = servingDescription
    }
}

/// Open Food Facts: base aberta com muitos produtos brasileiros.
public enum OpenFoodFacts {
    // A OFF guarda tudo em gramas por 100 g; convertemos para a unidade do app.
    static let map: [(String, NutrientKey, Double)] = [
        ("energy-kcal_100g", .kcal, 1),
        ("proteins_100g", .protein, 1),
        ("carbohydrates_100g", .carbs, 1),
        ("sugars_100g", .sugars, 1),
        ("added-sugars_100g", .addedSugars, 1),
        ("fat_100g", .fat, 1),
        ("saturated-fat_100g", .saturatedFat, 1),
        ("trans-fat_100g", .transFat, 1),
        ("fiber_100g", .fiber, 1),
        ("sodium_100g", .sodium, 1000),
        ("calcium_100g", .calcium, 1000),
        ("iron_100g", .iron, 1000),
        ("potassium_100g", .potassium, 1000),
        ("magnesium_100g", .magnesium, 1000),
        ("zinc_100g", .zinc, 1000),
        ("vitamin-a_100g", .vitaminA, 1_000_000),
        ("vitamin-c_100g", .vitaminC, 1000),
        ("vitamin-d_100g", .vitaminD, 1_000_000),
        ("vitamin-b12_100g", .vitaminB12, 1_000_000),
        ("cholesterol_100g", .cholesterol, 1000),
        ("phosphorus_100g", .phosphorus, 1000),
        ("copper_100g", .copper, 1000),
        ("manganese_100g", .manganese, 1000),
        ("selenium_100g", .selenium, 1_000_000),
        ("iodine_100g", .iodine, 1_000_000),
        ("vitamin-e_100g", .vitaminE, 1000),
        ("vitamin-k_100g", .vitaminK, 1_000_000),
        ("vitamin-b1_100g", .thiamin, 1000),
        ("vitamin-b2_100g", .riboflavin, 1000),
        ("vitamin-pp_100g", .niacin, 1000),
        ("pantothenic-acid_100g", .pantothenicAcid, 1000),
        ("vitamin-b6_100g", .vitaminB6, 1000),
        ("vitamin-b9_100g", .folate, 1_000_000),
        ("biotin_100g", .biotin, 1_000_000),
        ("omega-3-fat_100g", .omega3, 1),
        ("omega-6-fat_100g", .omega6, 1),
    ]

    static func number(_ v: Any?) -> Double? {
        if let d = v as? Double { return d.isFinite ? d : nil }
        if let i = v as? Int { return Double(i) }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return parseDecimal(s) }
        return nil
    }

    /// Converte o JSON de um produto. Sem proteína/carboidrato/gordura devolve nil (melhor fotografar a tabela).
    public static func draft(fromProduct p: [String: Any], barcode: String?) -> FoodDraft? {
        let n = p["nutriments"] as? [String: Any] ?? [:]
        var per100g: Nutrients = [:]
        for (offKey, key, factor) in map {
            if let v = number(n[offKey]) { per100g[key] = (v * factor * 1000).rounded() / 1000 }
        }
        if per100g[.kcal] == nil {
            if let kj = number(n["energy_100g"]) ?? number(n["energy-kj_100g"]) {
                per100g[.kcal] = (kj / 4.184).rounded()
            } else if per100g[.protein] != nil || per100g[.carbs] != nil {
                per100g[.kcal] = per100g.atwaterKcal.rounded()
            }
        }
        guard per100g[.protein] != nil || per100g[.carbs] != nil || per100g[.fat] != nil else { return nil }
        let name = ((p["product_name_pt"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? p["product_name"] as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        let brand = (p["brands"] as? String)?.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) }
        let serving = p["serving_size"] as? String
        return FoodDraft(
            name: name.isEmpty ? "Produto sem nome" : name,
            brand: brand?.isEmpty == false ? brand : nil,
            barcode: barcode ?? p["code"] as? String,
            per100g: per100g,
            servingGrams: number(p["serving_quantity"]),
            servingDescription: serving?.isEmpty == false ? serving : nil
        )
    }

    public static func draft(fromResponse data: Data, barcode: String?) -> FoodDraft? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              number(json["status"]) == 1, let product = json["product"] as? [String: Any] else { return nil }
        return draft(fromProduct: product, barcode: barcode)
    }

    static let fields = "code,product_name,product_name_pt,brands,serving_size,serving_quantity,nutriments"

    /// Busca por nome (Fanta, Fini, lasanha…). `brazil` usa o site brasileiro, que só lista produtos vendidos no Brasil.
    public static func searchURL(_ query: String, brazil: Bool, pageSize: Int = 30) -> URL? {
        var c = URLComponents(string: "https://\(brazil ? "br" : "world").openfoodfacts.org/cgi/search.pl")
        c?.queryItems = [
            URLQueryItem(name: "search_terms", value: query),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "sort_by", value: "unique_scans_n"),
            URLQueryItem(name: "fields", value: fields),
        ]
        return c?.url
    }

    /// Produtos com macros da resposta da busca (sem repetir o mesmo código de barras).
    public static func decodeSearch(_ data: Data) -> [FoodDraft] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let products = (json["products"] ?? json["hits"]) as? [[String: Any]] else { return [] }
        var seen = Set<String>()
        return products.compactMap { p in
            guard let d = draft(fromProduct: p, barcode: nil), d.name != "Produto sem nome" else { return nil }
            if let code = d.barcode {
                if seen.contains(code) { return nil }
                seen.insert(code)
            }
            return d
        }
    }

    /// Busca nova da OFF (search-a-licious), bem mais rápida que a antiga; filtra produtos vendidos no Brasil.
    public static func fastSearchURL(_ query: String, brazil: Bool, pageSize: Int = 30) -> URL? {
        var c = URLComponents(string: "https://search.openfoodfacts.org/search")
        let q = brazil ? "\(query) AND countries_tags:\"en:brazil\"" : query
        c?.queryItems = [
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "fields", value: fields),
            URLQueryItem(name: "langs", value: "pt"),
        ]
        return c?.url
    }

    static func get(_ url: URL?, session: URLSession) async -> [FoodDraft] {
        guard let url else { return [] }
        var req = URLRequest(url: url)
        req.setValue("HeavyFactor-iOS/1.0", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        guard let (data, response) = try? await session.data(for: req) else { return [] }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return [] }
        return decodeSearch(data)
    }

    /// Produtos do Brasil: as duas buscas da OFF ao mesmo tempo, fica a primeira que trouxer algo.
    static func searchBrazil(_ query: String, session: URLSession) async -> [FoodDraft] {
        await withTaskGroup(of: [FoodDraft].self) { group in
            group.addTask { await get(fastSearchURL(query, brazil: true), session: session) }
            group.addTask { await get(searchURL(query, brazil: true), session: session) }
            for await r in group where !r.isEmpty {
                group.cancelAll()
                return r
            }
            return []
        }
    }

    /// Primeiro os produtos do Brasil; se vierem poucos, completa com os do mundo.
    public static func search(_ query: String, session: URLSession = .shared) async throws -> [FoodDraft] {
        var out = await searchBrazil(query, session: session)
        if out.count < 5 {
            let codes = Set(out.compactMap(\.barcode))
            let world = (try? await searchOnce(query, brazil: false, session: session)) ?? []
            out += world.filter { $0.barcode.map { !codes.contains($0) } ?? true }
        }
        return out
    }

    static func searchOnce(_ query: String, brazil: Bool, session: URLSession) async throws -> [FoodDraft] {
        guard let url = searchURL(query, brazil: brazil) else { return [] }
        var req = URLRequest(url: url)
        req.setValue("HeavyFactor-iOS/1.0", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return [] }
        return decodeSearch(data)
    }

    public static func fetch(barcode: String, session: URLSession = .shared) async throws -> FoodDraft? {
        let code = barcode.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? barcode
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=\(fields)") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("HeavyFactor-iOS/1.0", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
        return draft(fromResponse: data, barcode: barcode)
    }
}
