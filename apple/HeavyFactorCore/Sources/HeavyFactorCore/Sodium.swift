import Foundation

/// Sódio do dia: total em mg, equivalente em sal, comparação com o limite (teto, não meta),
/// de onde ele veio e quais alimentos do dia não informam sódio (o total fica subestimado).
/// Mesma conta do app Expo (src/domain/sodium.ts) e do conector (get_sodium).
public enum Sodium {
    /// OMS (2012) e valor diário da ANVISA (IN 75/2020): menos de 2 g de sódio por dia (5 g de sal).
    public static let defaultLimit = 2_000
    public static let minLimit = 1_000
    public static let maxLimit = 5_000
    /// 1.500 (ideal da American Heart Association), 2.000 (OMS/ANVISA) e 2.300 (teto das Academias dos EUA, 2019).
    public static let options: [Option] = [
        Option(mg: 1_500, label: "1.500 mg (ideal, AHA)"),
        Option(mg: 2_000, label: "2.000 mg (OMS e ANVISA)"),
        Option(mg: 2_300, label: "2.300 mg (máximo, EUA)"),
    ]

    public struct Option: Hashable, Sendable {
        public var mg: Int
        public var label: String
    }
    /// Sal de cozinha (NaCl) tem ~40% de sódio: 1 g de sódio = 2,5 g de sal.
    public static let saltPerSodium = 2.5

    /// Limite válido (entre 1.000 e 5.000 mg); qualquer outra coisa vira o padrão.
    public static func limit(_ value: Int?) -> Int {
        guard let value, value >= minLimit, value <= maxLimit else { return defaultLimit }
        return value
    }

    public static func saltGrams(_ sodiumMg: Double) -> Double { sodiumMg * saltPerSodium / 1000 }

    public enum Status: String, Sendable { case ok, near, over }

    /// Perto do limite a partir de 75%, como o açúcar adicionado.
    public static func status(_ mg: Double, limit: Int) -> Status {
        guard limit > 0 else { return .ok }
        if mg > Double(limit) { return .over }
        return mg / Double(limit) >= 0.75 ? .near : .ok
    }

    public struct Source: Hashable, Sendable {
        public var foodId: String
        public var name: String
        public var mg: Double
        public var pct: Double
    }

    public struct Missing: Hashable, Sendable {
        public var foodId: String
        public var name: String
        public var grams: Double
    }

    public struct Day: Sendable {
        public var mg: Double
        public var limitMg: Int
        /// Alimentos que mais trouxeram sódio, do maior para o menor (somando os lançamentos do mesmo alimento).
        public var sources: [Source]
        /// Alimentos com calorias que não informam sódio: o total pode estar abaixo do real.
        public var missing: [Missing]

        public var saltG: Double { Sodium.saltGrams(mg) }
        public var ratio: Double { limitMg > 0 ? mg / Double(limitMg) : 0 }
        public var leftMg: Double { max(0, Double(limitMg) - mg) }
        public var status: Status { Sodium.status(mg, limit: limitMg) }
    }

    public static func day(_ entries: [DiaryEntry], foods: [String: Food], limit: Int = defaultLimit, fromSupplementsMg: Double = 0) -> Day {
        var byFood: [String: Source] = [:]
        var missing: [String: Missing] = [:]
        var order: [String] = []
        var missingOrder: [String] = []
        var mg = 0.0
        for e in entries {
            guard let f = foods[e.foodId], e.grams > 0 else { continue }
            guard let v = e.nutrients(f)[.sodium] else {
                // Água, café puro e afins não têm caloria nem sódio relevante: não contam como dado faltando.
                if (f.per100g[.kcal] ?? 0) > 0 {
                    if missing[f.id] == nil { missingOrder.append(f.id) }
                    missing[f.id, default: Missing(foodId: f.id, name: f.name, grams: 0)].grams += e.grams
                }
                continue
            }
            mg += v
            guard v > 0 else { continue }
            if byFood[f.id] == nil { order.append(f.id) }
            byFood[f.id, default: Source(foodId: f.id, name: f.name, mg: 0, pct: 0)].mg += v
        }
        mg += max(0, fromSupplementsMg)
        let total = mg
        let sources = order.compactMap { byFood[$0] }
            .map { Source(foodId: $0.foodId, name: $0.name, mg: $0.mg, pct: total > 0 ? $0.mg / total : 0) }
            .sorted { $0.mg > $1.mg }
        let miss = missingOrder.compactMap { missing[$0] }.sorted { $0.grams > $1.grams }
        return Day(mg: mg, limitMg: limit, sources: sources, missing: miss)
    }
}
