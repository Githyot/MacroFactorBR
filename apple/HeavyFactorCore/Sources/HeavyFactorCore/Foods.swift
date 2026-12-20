import Foundation

public enum FoodSource: String, Codable, Sendable { case taco, label, openfoodfacts, manual, recipe, shared, ai, tbca }
public enum FoodKind: String, Codable, Sendable { case food, supplement, recipe, dish }

public struct Food: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var brand: String?
    public var barcode: String?
    public var source: FoodSource
    public var kind: FoodKind?
    public var category: String?
    public var per100g: Nutrients
    public var servingGrams: Double?
    public var servingDescription: String?
    public var archived: Bool?
    public var createdAt: Date?
    /// Medidas caseiras da própria fonte (a TBCA traz colher, copo, prato…). nil = as regras do app.
    public var portions: [FoodPortion]?

    public init(
        id: String = UUID().uuidString, name: String, brand: String? = nil, barcode: String? = nil,
        source: FoodSource, kind: FoodKind? = .food, category: String? = nil, per100g: Nutrients,
        servingGrams: Double? = nil, servingDescription: String? = nil, createdAt: Date? = .now
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.source = source
        self.kind = kind
        self.category = category
        self.per100g = per100g
        self.servingGrams = servingGrams
        self.servingDescription = servingDescription
        self.createdAt = createdAt
    }

    /// Leitura tolerante: nutrientes com nome desconhecido ou fonte nova não derrubam o alimento
    /// (o conector do Claude e versões futuras do app podem gravar campos que esta versão não conhece).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        brand = try? c.decodeIfPresent(String.self, forKey: .brand)
        barcode = try? c.decodeIfPresent(String.self, forKey: .barcode)
        source = (try? c.decodeIfPresent(FoodSource.self, forKey: .source)) ?? .manual
        kind = try? c.decodeIfPresent(FoodKind.self, forKey: .kind)
        category = try? c.decodeIfPresent(String.self, forKey: .category)
        per100g = NutrientKey.lenient(c, .per100g) ?? [:]
        servingGrams = (try? c.decodeIfPresent(LenientNumber.self, forKey: .servingGrams))?.value
        servingDescription = try? c.decodeIfPresent(String.self, forKey: .servingDescription)
        archived = try? c.decodeIfPresent(Bool.self, forKey: .archived)
        createdAt = try? c.decodeIfPresent(Date.self, forKey: .createdAt)
        portions = try? c.decodeIfPresent([FoodPortion].self, forKey: .portions)
    }
}

public enum Meal: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, snack, dinner, supper
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .breakfast: "Café da manhã"
        case .lunch: "Almoço"
        case .snack: "Lanche"
        case .dinner: "Jantar"
        case .supper: "Ceia"
        }
    }

    public var symbol: String {
        switch self {
        case .breakfast: "sunrise"
        case .lunch: "sun.max"
        case .snack: "cup.and.saucer"
        case .dinner: "sunset"
        case .supper: "moon.stars"
        }
    }

    /// Refeição mais provável pelo horário.
    public static func `default`(hour: Int = Calendar.current.component(.hour, from: .now)) -> Meal {
        switch hour {
        case ..<10: .breakfast
        case ..<15: .lunch
        case ..<18: .snack
        case ..<22: .dinner
        default: .supper
        }
    }
}

public struct DiaryEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    /// AAAA-MM-DD no fuso do aparelho.
    public var date: String
    public var meal: Meal
    public var foodId: String
    public var grams: Double
    public var note: String?
    /// Medida escolhida ao registrar ("unidade", "fatia"…) e quantas; as gramas continuam valendo para as contas.
    public var portion: String?
    public var quantity: Double?

    /// "2 unidade (100 g)" ou "100 g".
    public var amountLabel: String {
        if portion == "ml" { return "\(formatNumber(grams)) ml" }
        if let portion, let quantity, portion != "g" {
            return "\(formatNumber(quantity, digits: 2)) \(portion) (\(formatNumber(grams)) g)"
        }
        return "\(formatNumber(grams)) g"
    }

    public init(id: String = UUID().uuidString, date: String, meal: Meal, foodId: String, grams: Double, note: String? = nil) {
        self.id = id
        self.date = date
        self.meal = meal
        self.foodId = foodId
        self.grams = grams
        self.note = note
    }

    public func nutrients(_ food: Food?) -> Nutrients {
        food?.per100g.scaled(toGrams: grams) ?? [:]
    }
}

public enum Diary {
    public static func totals(_ entries: [DiaryEntry], foods: [String: Food]) -> Nutrients {
        .sum(entries.map { $0.nutrients(foods[$0.foodId]) })
    }

    /// Alimentos mais usados recentemente (favoritos por horário).
    public static func recentFoodIds(_ entries: [DiaryEntry], meal: Meal? = nil, limit: Int = 12) -> [String] {
        var counts: [String: (n: Int, last: String)] = [:]
        for e in entries where meal == nil || e.meal == meal {
            let c = counts[e.foodId] ?? (0, "")
            counts[e.foodId] = (c.n + 1, max(c.last, e.date))
        }
        return counts.sorted { a, b in a.value.n != b.value.n ? a.value.n > b.value.n : a.value.last > b.value.last }
            .prefix(limit).map(\.key)
    }
}

// MARK: - Datas no formato AAAA-MM-DD

public enum DayKey {
    public static func from(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func date(_ key: String, calendar: Calendar = .current) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return .now }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? .now
    }

    public static func adding(_ days: Int, to key: String, calendar: Calendar = .current) -> String {
        from(calendar.date(byAdding: .day, value: days, to: date(key, calendar: calendar)) ?? .now, calendar: calendar)
    }

    public static var today: String { from(.now) }
}

// MARK: - Código de barras

/// Valida EAN-8, EAN-13, UPC-A e GTIN-14 pelo dígito verificador.
public func isValidGtin(_ code: String) -> Bool {
    guard code.has("^\\d{8}$|^\\d{12,14}$") else { return false }
    var digits = code.compactMap { $0.wholeNumberValue }
    let check = digits.removeLast()
    let sum = digits.reversed().enumerated().reduce(0) { s, p in s + p.element * (p.offset % 2 == 0 ? 3 : 1) }
    return (10 - sum % 10) % 10 == check
}

// MARK: - Busca em português

public enum FoodSearch {
    public static func normalize(_ s: String) -> String {
        s.withoutAccents
            .replacingPattern("[,.;()/-]+", with: " ")
            .replacingPattern("\\s+", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// "ovos" → "ovo", "feijões" → "feijao".
    static func singular(_ t: String) -> String {
        if t.count > 4, t.hasSuffix("oes") { return String(t.dropLast(3)) + "ao" }
        if t.count > 3, t.hasSuffix("s") { return String(t.dropLast()) }
        return t
    }

    /// Radical sem a vogal de gênero: "cozido" acha "cozida".
    static func stem(_ t: String) -> String {
        t.count > 4 && (t.hasSuffix("o") || t.hasSuffix("a")) ? String(t.dropLast()) : t
    }

    static let synonymGroups: [[String]] = [
        ["mandioca", "aipim", "macaxeira"],
        ["abobora", "jerimum"],
        ["tangerina", "mexerica", "bergamota", "mimosa"],
        ["pao frances", "pao de sal", "cacetinho", "pao careca", "carioquinha"],
        ["frango", "galinha"],
        ["batata doce", "batata-doce"],
        ["carne moida", "patinho moido", "moida"],
        ["carne", "bovina", "boi"],
        ["bolacha", "biscoito"],
        ["feijao", "feijoes"],
        ["refrigerante", "refri"],
        ["whey", "proteina do soro", "soro de leite"],
        ["clara", "albumina"],
        ["iogurte", "yogurt", "iogurt"],
        ["cuscuz", "cuscus"],
        ["tapioca", "beiju", "goma"],
        ["amendoim", "pasta de amendoim"],
        ["macarrao", "massa", "espaguete", "talharim"],
        ["file", "bife"],
        ["salsicha", "hot dog"],
        ["queijo minas", "minas frescal", "queijo branco"],
        ["requeijao", "catupiry"],
        ["mamao", "papaia"],
        ["beterraba", "beterava"],
    ]

    static let synonymIndex: [String: [String]] = {
        var out: [String: [String]] = [:]
        for g in synonymGroups { for w in g { out[w] = g } }
        return out
    }()

    static func expand(_ term: String) -> [String] {
        guard let g = synonymIndex[term] else { return [term] }
        var seen = Set<String>()
        return ([term] + g).filter { seen.insert($0).inserted }
    }

    /// O que quem digita "ovo" ou "feijão" quer ver primeiro.
    static let everyday = [
        "^ovo de galinha inteiro cozido", "^feijao carioca cozido", "^arroz tipo 1 cozido",
        "^frango peito sem pele grelhado", "^carne bovina patinho sem gordura grelhado",
        "^leite de vaca integral$", "^pao trigo frances", "^batata doce cozida", "^mandioca cozida",
        "^whey protein concentrado",
    ]

    /// Nome e texto de busca já normalizados, guardados entre buscas (com a TBCA são ~6.500 alimentos por tecla).
    nonisolated(unsafe) private static var cache: [String: (String, String, String)] = [:]
    private static let cacheLock = NSLock()

    static func normalized(_ f: Food) -> (name: String, hay: String) {
        let key = f.id
        cacheLock.lock()
        if let c = cache[key], c.0 == f.name { cacheLock.unlock(); return (c.1, c.2) }
        cacheLock.unlock()
        let name = normalize(f.name)
        let hay = "\(name) \(normalize(f.brand ?? "")) \(f.barcode ?? "") \(normalize(f.category ?? ""))"
        cacheLock.lock()
        cache[key] = (f.name, name, hay)
        cacheLock.unlock()
        return (name, hay)
    }

    /// Sinônimos regionais, plural e gênero; ordena pelo que começa com a busca e pelos nomes mais genéricos.
    public static func search(_ all: [Food], query: String) -> [Food] {
        let foods = all.filter { $0.archived != true }
        let q = normalize(query)
        guard !q.isEmpty else { return foods }
        let terms = q.split(separator: " ").map { expand(singular(String($0))).map(stem) }
        let wantsRaw = q.has("\\bcru")
        var scored: [(Food, Int)] = []
        for f in foods {
            let (name, hay) = normalized(f)
            guard terms.allSatisfy({ alts in alts.contains { hay.contains($0) } }) else { continue }
            var score = name.count
            if terms[0].contains(where: { name.hasPrefix($0) }) { score -= 100 }
            if f.source != .taco && f.source != .tbca { score -= 20 }
            if everyday.contains(where: { name.has($0) }) { score -= 25 }
            if !wantsRaw, name.has("\\bcrua?\\b") { score += 15 }
            for part in ["gema", "clara", "po", "desidratad", "pele"] where name.has("\\b\(part)") && !q.contains(part) {
                score += 12
            }
            scored.append((f, score))
        }
        return scored.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

// MARK: - Qualidade da proteína

public enum ProteinQuality {
    /// Fração de leucina na proteína, por tipo de fonte (van Vliet 2015; Gorissen 2018).
    public static func leucineFraction(_ food: Food) -> Double {
        let n = FoodSearch.normalize("\(food.name) \(food.category ?? "")")
        if n.has("whey|soro de leite|proteina do soro|caseina") { return 0.11 }
        if n.has("leite|iogurte|queijo|requeijao|ricota") { return 0.095 }
        if n.has("\\bovo|clara|albumina") { return 0.085 }
        if n.has("feijao|lentilha|grao de bico|ervilha") { return 0.075 }
        if n.has("carne|frango|bovin|porco|suin|patinho|peru|peixe|atum|sardinha|tilapia|salmao|soja|tofu|arroz|pao|aveia|trigo|milho") { return 0.08 }
        return 0.07
    }

    public static func leucinePer100g(_ food: Food) -> Double {
        food.per100g[.leucine] ?? (food.per100g[.protein] ?? 0) * leucineFraction(food)
    }

    /// Meta de leucina por refeição para estimular a síntese muscular.
    public static let leucinePerMealTarget = 2.5
}
