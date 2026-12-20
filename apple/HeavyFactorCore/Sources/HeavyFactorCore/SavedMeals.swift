import Foundation

/// Um alimento dentro de um prato salvo, com a medida em que foi guardado.
public struct SavedMealItem: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var foodId: String
    public var grams: Double
    public var portion: String?
    public var quantity: Double?

    public init(id: String = UUID().uuidString, foodId: String, grams: Double, portion: String? = nil, quantity: Double? = nil) {
        self.id = id
        self.foodId = foodId
        self.grams = grams
        self.portion = portion
        self.quantity = quantity
    }

    public init(entry e: DiaryEntry) {
        self.init(foodId: e.foodId, grams: e.grams, portion: e.portion, quantity: e.quantity)
    }

    /// Mesmo texto do diário: "2 unidade (100 g)" ou "100 g".
    public var amountLabel: String {
        var e = DiaryEntry(date: "", meal: .lunch, foodId: foodId, grams: grams)
        e.portion = portion
        e.quantity = quantity
        return e.amountLabel
    }
}

/// Prato salvo (combo): vários alimentos registrados de uma vez, como "arroz, feijão e frango".
public struct SavedMeal: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var items: [SavedMealItem]
    /// Refeição em que costuma entrar (aparece primeiro nela).
    public var meal: Meal?
    public var createdAt: Date
    public var lastUsedAt: Date?
    /// Lote (marmitas): peso total depois de pronto, em gramas. Os itens ficam com o peso cru.
    public var cookedWeight: Double?
    /// Lote: em quantas porções foi dividido.
    public var servings: Int?

    public init(id: String = UUID().uuidString, name: String, items: [SavedMealItem], meal: Meal? = nil,
                createdAt: Date = Date(), lastUsedAt: Date? = nil, cookedWeight: Double? = nil, servings: Int? = nil) {
        self.id = id
        self.name = name
        self.items = items
        self.meal = meal
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.cookedWeight = cookedWeight
        self.servings = servings
    }

    public var totalGrams: Double { items.reduce(0) { $0 + $1.grams } }

    // MARK: Lote com peso final (receita em lote)

    /// Prato preparado em lote: tem peso pronto ou foi dividido em porções.
    public var isBatch: Bool { (cookedWeight ?? 0) > 0 || (servings ?? 1) > 1 }

    /// Peso pronto do lote; sem ele, a soma crua (o app avisa).
    public var finalWeight: Double { (cookedWeight ?? 0) > 0 ? cookedWeight! : totalGrams }

    /// Peso pronto de uma porção (1.260 g ÷ 8 = 157,5 g).
    public var servingWeight: Double { finalWeight / Double(max(1, servings ?? 1)) }

    /// Multiplicador dos itens crus para `grams` gramas prontos do lote.
    public func scale(forCookedGrams grams: Double) -> Double {
        finalWeight > 0 ? grams / finalWeight : 0
    }

    /// Multiplicador dos itens crus para `count` porções do lote.
    public func scale(forServings count: Double) -> Double {
        count / Double(max(1, servings ?? 1))
    }

    /// Nutrientes por 100 g do lote pronto.
    public func per100gCooked(_ foods: [String: Food]) -> Nutrients {
        finalWeight > 0 ? totals(foods, scale: 100 / finalWeight) : [:]
    }

    public func totals(_ foods: [String: Food], scale: Double = 1) -> Nutrients {
        var out: Nutrients = [:]
        for i in items {
            guard let f = foods[i.foodId] else { continue }
            for (k, v) in f.per100g.scaled(toGrams: i.grams * scale) { out[k, default: 0] += v }
        }
        return out
    }

    /// Entradas do diário para registrar o prato inteiro (multiplicado por `scale`).
    /// Num lote, cada ingrediente entra com o peso cru equivalente e a anotação "224 g cru · lote Batata airfryer".
    public func entries(date: String, meal: Meal, scale: Double = 1) -> [DiaryEntry] {
        items.map { i in
            var e = DiaryEntry(date: date, meal: meal, foodId: i.foodId, grams: (i.grams * scale * 10).rounded() / 10)
            if isBatch {
                e.note = "\(formatNumber(e.grams, digits: 1)) g cru · lote \(name)"
            } else {
                e.portion = i.portion
                e.quantity = i.quantity.map { ($0 * scale * 100).rounded() / 100 }
            }
            return e
        }
    }

    /// Ordem da lista: os da refeição atual primeiro, depois os usados há menos tempo.
    public static func sorted(_ meals: [SavedMeal], for meal: Meal?) -> [SavedMeal] {
        meals.sorted { a, b in
            let am = a.meal == meal, bm = b.meal == meal
            if am != bm { return am }
            let au = a.lastUsedAt ?? a.createdAt, bu = b.lastUsedAt ?? b.createdAt
            if au != bu { return au > bu }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
    }

    /// Busca pelo nome do prato ou de um dos alimentos dele.
    public static func search(_ meals: [SavedMeal], query: String, foods: [String: Food]) -> [SavedMeal] {
        let q = fold(query)
        guard !q.isEmpty else { return meals }
        return meals.filter { m in
            fold(m.name).contains(q) || m.items.contains { foods[$0.foodId].map { fold($0.name).contains(q) } ?? false }
        }
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
            .trimmingCharacters(in: .whitespaces)
    }
}

/// Prato sugerido: o que a pessoa mais repete naquela refeição nas últimas semanas.
public enum MealSuggestion {
    public static let suggestedId = "suggested"

    /// Combinação de alimentos mais frequente na refeição (pelo menos 2 dias), com as quantidades do dia mais recente.
    /// Não sugere o que já foi registrado hoje nessa refeição.
    public static func suggest(_ entries: [DiaryEntry], meal: Meal, today: String, days: Int = 28,
                               foods: [String: Food] = [:]) -> SavedMeal? {
        let from = DayKey.adding(-days, to: today)
        var byDay: [String: [DiaryEntry]] = [:]
        for e in entries where e.meal == meal && e.date >= from && e.date < today {
            byDay[e.date, default: []].append(e)
        }
        var count: [Set<String>: Int] = [:]
        var latest: [Set<String>: String] = [:]
        for (day, list) in byDay {
            let key = Set(list.map(\.foodId))
            count[key, default: 0] += 1
            if day > latest[key] ?? "" { latest[key] = day }
        }
        guard let best = count.filter({ $0.value >= 2 }).max(by: { a, b in
            a.value != b.value ? a.value < b.value : (latest[a.key] ?? "") < (latest[b.key] ?? "")
        }), let day = latest[best.key], let items = byDay[day] else { return nil }
        let todayIds = Set(entries.filter { $0.date == today && $0.meal == meal }.map(\.foodId))
        if best.key.isSubset(of: todayIds) { return nil }
        let names = items.compactMap { foods[$0.foodId]?.name.split(separator: ",").first.map(String.init) }
        return SavedMeal(id: suggestedId, name: names.isEmpty ? "Prato sugerido" : names.joined(separator: " + "),
                         items: items.map(SavedMealItem.init(entry:)), meal: meal,
                         createdAt: Date(), lastUsedAt: nil)
    }

    /// Quantos dias a combinação apareceu (para o texto "você comeu isso 5 vezes").
    public static func timesEaten(_ entries: [DiaryEntry], meal: SavedMeal, slot: Meal, today: String, days: Int = 28) -> Int {
        let key = Set(meal.items.map(\.foodId))
        let from = DayKey.adding(-days, to: today)
        var byDay: [String: Set<String>] = [:]
        for e in entries where e.meal == slot && e.date >= from && e.date < today { byDay[e.date, default: []].insert(e.foodId) }
        return byDay.values.filter { $0 == key }.count
    }
}
