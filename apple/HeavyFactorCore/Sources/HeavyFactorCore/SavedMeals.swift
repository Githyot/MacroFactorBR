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

    public init(id: String = UUID().uuidString, name: String, items: [SavedMealItem], meal: Meal? = nil,
                createdAt: Date = Date(), lastUsedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.items = items
        self.meal = meal
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
    }

    public var totalGrams: Double { items.reduce(0) { $0 + $1.grams } }

    public func totals(_ foods: [String: Food], scale: Double = 1) -> Nutrients {
        var out: Nutrients = [:]
        for i in items {
            guard let f = foods[i.foodId] else { continue }
            for (k, v) in f.per100g.scaled(toGrams: i.grams * scale) { out[k, default: 0] += v }
        }
        return out
    }

    /// Entradas do diário para registrar o prato inteiro (multiplicado por `scale`).
    public func entries(date: String, meal: Meal, scale: Double = 1) -> [DiaryEntry] {
        items.map { i in
            var e = DiaryEntry(date: date, meal: meal, foodId: i.foodId, grams: (i.grams * scale * 10).rounded() / 10)
            e.portion = i.portion
            e.quantity = i.quantity.map { ($0 * scale * 100).rounded() / 100 }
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
