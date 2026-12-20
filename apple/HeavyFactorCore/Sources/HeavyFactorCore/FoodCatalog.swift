import Foundation

/// Base de alimentos do HeavyFactor no Supabase (tabela food_catalog, migration 0003): TACO, produtos do
/// Brasil do Open Food Facts, rótulos conferidos e rótulos enviados por usuários. O app consulta pelas
/// funções `search_food_catalog` e `food_by_barcode` quando o conector do Claude está ligado.
public struct CatalogHit: Decodable, Equatable, Sendable {
    public var id: String
    /// taco, off, heavyfactor ou shared.
    public var source: String
    public var barcode: String?
    public var name: String
    public var brand: String?
    public var category: String?
    public var per100g: Nutrients
    public var servingGrams: Double?
    public var servingDescription: String?
    public var liquid: Bool
    /// verified, pending (rótulo de usuário ainda não conferido) ou rejected.
    public var status: String

    enum CodingKeys: String, CodingKey {
        case id, source, barcode, name, brand, category, per100g, liquid, status
        case servingGrams = "serving_grams"
        case servingDescription = "serving_description"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        source = try c.decode(String.self, forKey: .source)
        barcode = try c.decodeIfPresent(String.self, forKey: .barcode)
        name = try c.decode(String.self, forKey: .name)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        // Chave que o app não conhece é ignorada, não derruba o alimento.
        let raw = (try? c.decodeIfPresent([String: Double?].self, forKey: .per100g)) ?? nil
        var n: Nutrients = [:]
        for (k, v) in raw ?? [:] { if let key = NutrientKey(rawValue: k), let v, v.isFinite { n[key] = v } }
        per100g = n
        servingGrams = try c.decodeIfPresent(Double.self, forKey: .servingGrams)
        servingDescription = try c.decodeIfPresent(String.self, forKey: .servingDescription)
        liquid = (try c.decodeIfPresent(Bool.self, forKey: .liquid)) ?? false
        status = (try c.decodeIfPresent(String.self, forKey: .status)) ?? "verified"
    }

    public var isUsable: Bool { status != "rejected" && per100g[.kcal] != nil }

    /// Origem gravada no alimento (só valores que o app e o conector já conhecem).
    public var foodSource: FoodSource {
        switch source {
        case "taco": .taco
        case "heavyfactor": .label
        case "shared": .shared
        default: .openfoodfacts
        }
    }

    public var sourceLabel: String {
        switch source {
        case "taco": "TACO"
        case "heavyfactor": "Rótulo conferido"
        case "shared": status == "verified" ? "Comunidade" : "Comunidade (a conferir)"
        default: "Open Food Facts"
        }
    }

    public var draft: FoodDraft {
        FoodDraft(name: name, brand: brand, barcode: barcode, per100g: per100g,
                  servingGrams: servingGrams, servingDescription: servingDescription)
    }
}

public enum FoodCatalog {
    public static func decode(_ data: Data) throws -> [CatalogHit] {
        try JSONDecoder().decode([CatalogHit].self, from: data).filter(\.isUsable)
    }

    /// Junta a busca da base embutida com a da base online: rótulos conferidos e da comunidade primeiro,
    /// depois o que já estava na lista, e por fim os produtos online que faltavam. Um produto por código.
    public static func merge(local: [FoodDraft], online: [CatalogHit]) -> [FoodDraft] {
        let products = online.filter { $0.source != "taco" } // a TACO já vem no app
        let first = products.filter { $0.source == "heavyfactor" || $0.source == "shared" }.map(\.draft)
        let rest = products.filter { $0.source == "off" }.map(\.draft)
        var seen = Set<String>()
        var out: [FoodDraft] = []
        for d in first + local + rest {
            if let code = d.barcode {
                let key = String(code.drop { $0 == "0" })
                if seen.contains(key) { continue }
                seen.insert(key)
            }
            out.append(d)
        }
        return out
    }
}
