import Foundation

// Suplementação: protocolo diário de suplementos, vitaminas e medicamentos, com as doses
// marcadas a cada dia. Mesmo formato do app TypeScript (src/domain/supplements.ts).
// Medicamentos: o app só registra, nunca sugere dose.

public enum SupplementKind: String, Codable, CaseIterable, Sendable {
    case suplemento, vitamina, medicamento

    public var label: String {
        switch self {
        case .suplemento: "Suplemento"
        case .vitamina: "Vitamina ou mineral"
        case .medicamento: "Medicamento"
        }
    }

    public var symbol: String {
        switch self {
        case .suplemento: "flask"
        case .vitamina: "leaf"
        case .medicamento: "pills"
        }
    }
}

public enum DoseUnit: String, Codable, CaseIterable, Sendable {
    case g, mg, mcg, UI
    case capsula = "cápsula"
    case comprimido, gota, ml
}

public struct Supplement: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var kind: SupplementKind
    public var dose: Double
    public var unit: DoseUnit
    public var timesPerDay: Int
    /// Horários de cada dose, só para exibir.
    public var times: [String]?
    /// Dias da semana (0 = domingo). Vazio = todos os dias.
    public var weekdays: [Int]?
    /// Micronutrientes por dose (somam ao painel de micros).
    public var nutrients: Nutrients?
    public var note: String?
    public var archived: Bool?
    public var createdAt: String

    public init(id: String = UUID().uuidString, name: String, kind: SupplementKind, dose: Double, unit: DoseUnit,
                timesPerDay: Int = 1, times: [String]? = nil, weekdays: [Int]? = nil, nutrients: Nutrients? = nil, note: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.dose = dose
        self.unit = unit
        self.timesPerDay = timesPerDay
        self.times = times
        self.weekdays = weekdays
        self.nutrients = nutrients
        self.note = note
        createdAt = ISODate.string(.now)
    }

    public var doseText: String {
        let n = formatNumber(dose, digits: 2)
        switch unit {
        case .capsula, .comprimido, .gota: return "\(n) \(unit.rawValue)\(dose == 1 ? "" : "s")"
        default: return "\(n) \(unit.rawValue)"
        }
    }

    /// Doses programadas no dia (0 se não for dia dele).
    public func scheduledDoses(on day: String) -> Int {
        if archived == true { return 0 }
        if let w = weekdays, !w.isEmpty {
            let weekday = Calendar(identifier: .gregorian).component(.weekday, from: DayKey.date(day)) - 1
            if !w.contains(weekday) { return 0 }
        }
        return timesPerDay
    }
}

/// Modelo pronto para adicionar ao protocolo.
public extension Supplement {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(SupplementKind.self, forKey: .kind)
        dose = try c.decode(Double.self, forKey: .dose)
        unit = try c.decode(DoseUnit.self, forKey: .unit)
        timesPerDay = try c.decode(Int.self, forKey: .timesPerDay)
        times = try c.decodeIfPresent([String].self, forKey: .times)
        weekdays = try c.decodeIfPresent([Int].self, forKey: .weekdays)
        nutrients = try c.decodeNutrientsIfPresent(forKey: .nutrients)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived)
        createdAt = try c.decode(String.self, forKey: .createdAt)
    }
}

public struct SupplementPreset: Codable, Identifiable, Sendable {
    public var presetId: String
    public var name: String
    public var kind: SupplementKind
    public var dose: Double
    public var unit: DoseUnit
    public var timesPerDay: Int
    public var times: [String]?
    public var weekdays: [Int]?
    public var nutrients: Nutrients?
    public var why: String
    public var id: String { presetId }

    public var supplement: Supplement {
        Supplement(id: presetId, name: name, kind: kind, dose: dose, unit: unit, timesPerDay: timesPerDay,
                   times: times, weekdays: weekdays, nutrients: nutrients)
    }
}

/// Doses tomadas: dia → id do suplemento → quantas doses.
public typealias SupplementLog = [String: [String: Int]]

public enum SupplementMath {
    public static let presets: [SupplementPreset] = {
        guard let url = Bundle.module.url(forResource: "supplement-presets", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([SupplementPreset].self, from: data)) ?? []
    }()

    /// Limites superiores de ingestão (adultos), somando comida e suplemento.
    public static let upperLimits: Nutrients = [.vitaminA: 3000, .vitaminC: 2000, .vitaminD: 100, .zinc: 40, .iron: 45, .calcium: 2500]
    static let magnesiumSupplementUL = 350.0

    public static func nutrients(_ supplements: [String: Supplement], taken: [String: Int]?) -> Nutrients {
        var out: Nutrients = [:]
        for (id, count) in taken ?? [:] where count > 0 {
            guard let n = supplements[id]?.nutrients else { continue }
            for (k, v) in n { out[k, default: 0] += v * Double(count) }
        }
        return out
    }

    public struct LimitWarning: Hashable, Sendable {
        public var key: NutrientKey
        public var total: Double
        public var limit: Double
    }

    /// Nutrientes que passaram do limite seguro, quando o suplemento contribui.
    public static func warnings(food: Nutrients, supplements supp: Nutrients) -> [LimitWarning] {
        var out: [LimitWarning] = []
        for (k, limit) in upperLimits {
            let fromSupp = supp[k] ?? 0
            let total = (food[k] ?? 0) + fromSupp
            if fromSupp > 0, total > limit { out.append(.init(key: k, total: total, limit: limit)) }
        }
        if let mg = supp[.magnesium], mg > magnesiumSupplementUL {
            out.append(.init(key: .magnesium, total: mg, limit: magnesiumSupplementUL))
        }
        return out.sorted { $0.key.rawValue < $1.key.rawValue }
    }

    /// Fração das doses programadas que foram marcadas nos dias dados.
    public static func adherence(_ supplements: [String: Supplement], log: SupplementLog, days: [String]) -> Double? {
        var planned = 0, done = 0
        for d in days {
            for s in supplements.values {
                let n = s.scheduledDoses(on: d)
                planned += n
                done += min(n, log[d]?[s.id] ?? 0)
            }
        }
        return planned > 0 ? Double(done) / Double(planned) : nil
    }

    /// Pó de proteína, hipercalórico etc.
    public static func isSupplementFood(_ f: Food) -> Bool {
        if f.kind == .supplement { return true }
        if f.kind == .recipe || f.kind == .dish || f.source == .taco || f.source == .tbca { return false }
        return FoodSearch.normalize(f.name).has("\\b(whey|albumina|caseina|hipercalorico|mass|protein|proteina (isolada|concentrada|hidrolisada|em po|vegana|vegetal|de soja|de ervilha))\\b")
    }

    /// Proteína do dia separada em comida × suplemento.
    public static func proteinSplit(_ entries: [DiaryEntry], foods: [String: Food]) -> (food: Double, supplement: Double) {
        var food = 0.0, supp = 0.0
        for e in entries {
            guard let f = foods[e.foodId] else { continue }
            let p = (f.per100g[.protein] ?? 0) * e.grams / 100
            if isSupplementFood(f) { supp += p } else { food += p }
        }
        return (food, supp)
    }
}
