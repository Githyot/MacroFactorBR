import Foundation

/// Nutrientes acompanhados pelo app. Valores de alimentos são sempre por 100 g (ou 100 ml).
public enum NutrientKey: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
    case kcal, protein, carbs, sugars, addedSugars, fat, saturatedFat, transFat, fiber
    case sodium, calcium, iron, potassium, magnesium, zinc
    case vitaminA, vitaminC, vitaminD, vitaminB12, cholesterol, leucine
    case phosphorus, copper, manganese, selenium, iodine
    case vitaminE, vitaminK, thiamin, riboflavin, niacin, pantothenicAcid, vitaminB6, folate, biotin, choline
    case omega3, epaDha, omega6

    public enum Group: String, Sendable { case energia, macro, micro }

    public var label: String {
        switch self {
        case .kcal: "Valor energético"
        case .protein: "Proteínas"
        case .carbs: "Carboidratos"
        case .sugars: "Açúcares totais"
        case .addedSugars: "Açúcares adicionados"
        case .fat: "Gorduras totais"
        case .saturatedFat: "Gorduras saturadas"
        case .transFat: "Gorduras trans"
        case .fiber: "Fibra alimentar"
        case .sodium: "Sódio"
        case .calcium: "Cálcio"
        case .iron: "Ferro"
        case .potassium: "Potássio"
        case .magnesium: "Magnésio"
        case .zinc: "Zinco"
        case .vitaminA: "Vitamina A"
        case .vitaminC: "Vitamina C"
        case .vitaminD: "Vitamina D"
        case .vitaminB12: "Vitamina B12"
        case .cholesterol: "Colesterol"
        case .leucine: "Leucina"
        case .phosphorus: "Fósforo"
        case .copper: "Cobre"
        case .manganese: "Manganês"
        case .selenium: "Selênio"
        case .iodine: "Iodo"
        case .vitaminE: "Vitamina E"
        case .vitaminK: "Vitamina K"
        case .thiamin: "Tiamina (B1)"
        case .riboflavin: "Riboflavina (B2)"
        case .niacin: "Niacina (B3)"
        case .pantothenicAcid: "Ácido pantotênico (B5)"
        case .vitaminB6: "Vitamina B6"
        case .folate: "Folato (B9)"
        case .biotin: "Biotina (B7)"
        case .choline: "Colina"
        case .omega3: "Ômega-3 (total)"
        case .epaDha: "Ômega-3 EPA + DHA"
        case .omega6: "Ômega-6"
        }
    }

    public var unit: String {
        switch self {
        case .kcal: "kcal"
        case .sodium, .calcium, .iron, .potassium, .magnesium, .zinc, .vitaminC, .cholesterol,
             .phosphorus, .copper, .manganese, .vitaminE, .thiamin, .riboflavin, .niacin,
             .pantothenicAcid, .vitaminB6, .choline: "mg"
        case .vitaminA, .vitaminD, .vitaminB12, .selenium, .iodine, .vitaminK, .folate, .biotin: "µg"
        default: "g"
        }
    }

    public var group: Group {
        switch self {
        case .kcal: .energia
        case .sodium, .calcium, .iron, .potassium, .magnesium, .zinc,
             .vitaminA, .vitaminC, .vitaminD, .vitaminB12, .cholesterol,
             .phosphorus, .copper, .manganese, .selenium, .iodine, .vitaminE, .vitaminK,
             .thiamin, .riboflavin, .niacin, .pantothenicAcid, .vitaminB6, .folate, .biotin, .choline: .micro
        default: .macro
        }
    }

    /// Sódio, açúcar adicionado e gorduras ruins são limites máximos, não metas.
    public var isUpperLimit: Bool {
        [.sodium, .addedSugars, .saturatedFat, .transFat].contains(self)
    }

    /// Valores diários de referência para adultos (ANVISA, IN 75/2020, Anexo II).
    public var dailyReference: Double? {
        switch self {
        case .fiber: 25
        case .sodium: 2000
        case .calcium: 1000
        case .iron: 14
        case .potassium: 3500
        case .magnesium: 420
        case .zinc: 11
        case .vitaminA: 800
        case .vitaminC: 100
        case .vitaminD: 15
        case .vitaminB12: 2.4
        case .phosphorus: 700
        case .copper: 0.9
        case .manganese: 3
        case .selenium: 60
        case .iodine: 150
        case .vitaminE: 15
        case .vitaminK: 120
        case .thiamin: 1.2
        case .riboflavin: 1.2
        case .niacin: 15
        case .pantothenicAcid: 5
        case .vitaminB6: 1.3
        case .folate: 400
        case .biotin: 30
        case .choline: 550
        default: nil
        }
    }
}

public typealias Nutrients = [NutrientKey: Double]

public extension NutrientKey {
    /// Nomes alternativos gravados por outras fontes (ex.: o conector já gravou "sugar").
    static let aliases: [String: NutrientKey] = [
        "sugar": .sugars, "sugarsTotal": .sugars, "added_sugars": .addedSugars, "addedSugar": .addedSugars,
        "saturated_fat": .saturatedFat, "trans_fat": .transFat, "fibre": .fiber, "carbohydrates": .carbs,
        "energy": .kcal, "calories": .kcal,
    ]

    /// Lê os nutrientes ignorando chaves desconhecidas e valores que não são número, em vez de falhar
    /// o alimento inteiro (antes uma chave estranha fazia o app perder todos os alimentos da nuvem).
    static func lenient<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Nutrients? {
        guard let raw = try? c.decodeIfPresent([String: LenientNumber].self, forKey: key) else { return nil }
        var out: Nutrients = [:]
        for (k, v) in raw {
            guard let n = v.value, n.isFinite, let nk = NutrientKey(rawValue: k) ?? aliases[k] else { continue }
            if out[nk] == nil || NutrientKey(rawValue: k) != nil { out[nk] = n }
        }
        return out
    }
}

/// Número que aceita também texto ("12,5") e null sem quebrar a leitura.
public struct LenientNumber: Decodable, Sendable {
    public let value: Double?
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) { value = d }
        else if let s = try? c.decode(String.self) { value = Double(s.replacingOccurrences(of: ",", with: ".")) }
        else { value = nil }
    }
}

public extension Dictionary where Key == NutrientKey, Value == Double {
    /// Escala valores por 100 g para a quantidade consumida.
    func scaled(toGrams grams: Double) -> Nutrients {
        let factor = grams / 100
        return compactMapValues { $0.isFinite ? $0 * factor : nil }
    }

    static func sum(_ list: [Nutrients]) -> Nutrients {
        var out: Nutrients = [:]
        for n in list {
            for (k, v) in n where v.isFinite { out[k, default: 0] += v }
        }
        return out
    }

    /// Energia pelos fatores de Atwater, usada quando o rótulo não traz kcal.
    var atwaterKcal: Double {
        (self[.protein] ?? 0) * 4 + (self[.carbs] ?? 0) * 4 + (self[.fat] ?? 0) * 9
    }
}

/// "12,5 g", "1.250 kcal", "–" quando não há valor.
public func formatAmount(_ value: Double?, unit: String) -> String {
    guard let value, value.isFinite else { return "–" }
    let digits = value >= 100 || unit == "kcal" ? 0 : value >= 1 ? 1 : 2
    return "\(formatNumber(value, digits: digits)) \(unit)"
}

public func formatNumber(_ value: Double, digits: Int = 0) -> String {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "pt_BR")
    f.numberStyle = .decimal
    f.maximumFractionDigits = digits
    f.minimumFractionDigits = 0
    return f.string(from: NSNumber(value: value)) ?? String(value)
}


/// Confere se as calorias batem com os macros (4 kcal/g de proteína e carboidrato, 9 de gordura).
public enum MacroCheck {
    /// Diferença relativa entre a kcal informada e a calculada pelos macros; nil se não dá para comparar.
    public static func mismatch(_ n: Nutrients) -> Double? {
        guard let kcal = n[.kcal], kcal >= 40 else { return nil }
        let calc = 4 * (n[.protein] ?? 0) + 4 * (n[.carbs] ?? 0) + 9 * (n[.fat] ?? 0)
        guard calc > 0 else { return nil }
        return abs(kcal - calc) / kcal
    }

    /// Mais de 15% de diferença (e 20 kcal): provável erro de cadastro (álcool e polióis também explicam).
    public static func isSuspicious(_ n: Nutrients) -> Bool {
        guard let m = mismatch(n), let kcal = n[.kcal] else { return false }
        let calc = 4 * (n[.protein] ?? 0) + 4 * (n[.carbs] ?? 0) + 9 * (n[.fat] ?? 0)
        return m > 0.15 && abs(kcal - calc) > 20
    }
}
