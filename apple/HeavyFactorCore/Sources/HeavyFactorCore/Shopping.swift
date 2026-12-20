import Foundation

// Lista de compras da semana: pratos salvos × quantas vezes, somados em peso cru (o que se compra),
// separados por seção do mercado, com itens para marcar e o preço pago de cada um.
// Mesma lógica e mesmo JSON de src/domain/shopping.ts (app Expo e conector do Claude).
// Datas são AAAA-MM-DD (texto), para servir aos dois apps.

public enum ShoppingCategory: String, Codable, CaseIterable, Sendable {
    case protein, dairy, grains, veg, fruit, pantry, other

    public var label: String {
        switch self {
        case .protein: "Proteínas"
        case .dairy: "Laticínios"
        case .grains: "Carboidratos e grãos"
        case .veg: "Verduras e legumes"
        case .fruit: "Frutas"
        case .pantry: "Despensa"
        case .other: "Outros"
        }
    }

    public var emoji: String {
        switch self {
        case .protein: "🥩"
        case .dairy: "🥛"
        case .grains: "🍚"
        case .veg: "🥦"
        case .fruit: "🍎"
        case .pantry: "🧂"
        case .other: "🛒"
        }
    }
}

public enum ShoppingUnit: String, Codable, CaseIterable, Sendable {
    case g, kg, un, ml
    case liter = "L"
}

public struct ShoppingListItem: Codable, Hashable, Sendable, Identifiable {
    /// Gerados: "gen-<nome>"; avulsos: id novo.
    public var id: String
    public var name: String
    public var amount: Double
    public var unit: ShoppingUnit
    public var category: ShoppingCategory
    public var checked: Bool
    /// Alimentos que somaram neste item (gerados).
    public var foodIds: [String]?
    /// Peso pronto somado no plano, quando o item foi convertido para cru.
    public var cookedGrams: Double?
    /// Adicionado à mão (fica quando a lista é gerada de novo).
    public var manual: Bool?
    /// Quanto pagou pelo item inteiro nesta semana, em reais.
    public var priceBrl: Double?

    public init(id: String = UUID().uuidString, name: String, amount: Double, unit: ShoppingUnit, category: ShoppingCategory,
                checked: Bool = false, foodIds: [String]? = nil, cookedGrams: Double? = nil, manual: Bool? = nil, priceBrl: Double? = nil) {
        self.id = id
        self.name = name
        self.amount = amount
        self.unit = unit
        self.category = category
        self.checked = checked
        self.foodIds = foodIds
        self.cookedGrams = cookedGrams
        self.manual = manual
        self.priceBrl = priceBrl
    }
}

public struct ShoppingPlanMeal: Codable, Hashable, Sendable {
    public var mealId: String
    public var times: Int
    public init(mealId: String, times: Int) {
        self.mealId = mealId
        self.times = times
    }
}

/// Lista da semana em andamento.
public struct ShoppingList: Codable, Hashable, Sendable {
    public var startDate: String
    public var plan: [ShoppingPlanMeal]
    public var items: [String: ShoppingListItem]

    public init(startDate: String, plan: [ShoppingPlanMeal] = [], items: [String: ShoppingListItem] = [:]) {
        self.startDate = startDate
        self.plan = plan
        self.items = items
    }
}

/// Semana concluída, guardada para o histórico de preços.
public struct ShoppingWeek: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var startDate: String
    public var closedAt: String
    public var items: [ShoppingListItem]
    public var totalBrl: Double

    public init(id: String, startDate: String, closedAt: String, items: [ShoppingListItem], totalBrl: Double) {
        self.id = id
        self.startDate = startDate
        self.closedAt = closedAt
        self.items = items
        self.totalBrl = totalBrl
    }
}

public struct UnitPrice: Hashable, Sendable {
    public var value: Double
    /// "kg", "L" ou "un".
    public var per: String
}

public enum Shopping {
    // ---------- nomes, seções e rendimento ----------

    /// Mesmo que normalizeSearch do app Expo.
    static func normalize(_ s: String) -> String {
        s.withoutAccents
            .replacingPattern("[,.;()/-]+", with: " ")
            .replacingPattern("\\s+", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    static let cooked = "cozid|grelhad|assad|frit|refogad|ensopad|\\bpronto\\b"
    static let nameNoise = "^(cozid|grelhad|assad|frit|refogad|ensopad|cru\\b|crua\\b|crus\\b|cruas\\b|\\d+ ?min)"

    /// Peso pronto ÷ peso cru, para comprar a quantidade certa do que se come cozido.
    public static let yields: [(match: String, factor: Double)] = [
        ("\\barroz\\b", 2.8),
        ("macarrao|espaguete|massa|talharim|penne|parafuso", 2.4),
        ("feijao|lentilha|grao de bico|ervilha seca", 2.5),
        ("quinoa", 2.7),
        ("frango|galinha|\\bperu\\b|sobrecoxa|coxa", 0.75),
        ("carne|patinho|alcatra|contra file|file mignon|maminha|picanha|acem|coxao|musculo|bovin|fraldinha", 0.65),
        ("porco|suin|lombo|pernil|bisteca", 0.7),
        ("peixe|tilapia|salmao|merluza|pescada|atum|sardinha|bacalhau|cacao|corvina|truta", 0.8),
        ("batata|mandioca|aipim|macaxeira|inhame|\\bcara\\b", 0.95),
    ]

    static let categoryRules: [(ShoppingCategory, String)] = [
        (.pantry, "^(azeite|oleo|sal|acucar|adocante|mel|vinagre|molho|tempero|cafe|cha|creatina|fermento|alho|cebola|limao|colorau|pimenta do reino|oregano|ketchup|mostarda|maionese|caldo)\\b"),
        (.dairy, "^(leite|iogurte|queijo|requeijao|ricota|manteiga|creme de leite|coalhada|kefir|cottage|nata)\\b"),
        (.protein, "^(frango|carne|patinho|alcatra|acem|file|coxao|musculo|picanha|maminha|fraldinha|peito de peru|peru|presunto|peixe|sardinha|atum|tilapia|salmao|merluza|pescada|bacalhau|camarao|ovo|ovos|whey|proteina|porco|lombo|pernil|bisteca|linguica|figado|hamburguer|tofu)\\b|whey|proteina"),
        (.fruit, "^(maca|banana|uva|laranja|mamao|manga|abacaxi|morango|melancia|melao|pera|abacate|kiwi|goiaba|tangerina|mexerica|acai|ameixa|pessego|caqui|maracuja|coco|cereja|framboesa|mirtilo|amora|jabuticaba|caju|pitanga|acerola|figo|lichia|carambola|graviola|pinha|fruta)\\b"),
        (.veg, "^(alface|tomate|brocolis|cenoura|espinafre|couve|repolho|abobrinha|abobora|pepino|beterraba|chuchu|vagem|pimentao|berinjela|quiabo|rucula|agriao|cheiro verde|salsa|cebolinha|coentro|acelga|almeirao|jilo|maxixe|palmito|cogumelo|champignon|rabanete|nabo|aspargo|ervilha|milho verde|salada|legume|verdura)\\b"),
        (.grains, "^(arroz|feijao|batata|mandioca|aipim|macaxeira|inhame|cara|aveia|pao|macarrao|cuscuz|tapioca|milho|quinoa|lentilha|grao de bico|granola|farinha|farofa|biscoito|bolacha|torrada|linhaca|chia|gergelim|castanha|amendoim|nozes|amendoa|pasta de amendoim|cereal|polvilho|goma|wrap|rap10)\\b"),
    ]

    /// Seção do mercado pelo nome do alimento.
    public static func category(_ name: String) -> ShoppingCategory {
        let n = normalize(name)
        for (cat, re) in categoryRules where n.has(re) { return cat }
        return .other
    }

    /// Fator pronto ÷ cru quando o alimento do prato é cozido (arroz cozido, frango grelhado…).
    public static func cookedYield(_ name: String) -> Double? {
        let n = normalize(name)
        // Ovo cozido pesa o mesmo que cru ("de galinha" não é frango).
        guard n.has(cooked), !n.has("^ovos?\\b") else { return nil }
        return yields.first { n.has($0.match) }?.factor
    }

    /// Nome do que se compra: tira "cozido", "grelhado", "cru" e afins.
    public static func purchaseName(_ name: String) -> String {
        let parts = name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !normalize($0).has(nameNoise) }
        let out = parts.isEmpty ? name.trimmingCharacters(in: .whitespaces) : parts.joined(separator: ", ")
        return out.prefix(1).uppercased() + out.dropFirst()
    }

    /// Chave estável para juntar o mesmo item entre semanas (id dos gerados e histórico de preços).
    public static func key(_ name: String) -> String {
        normalize(name).replacingPattern("[^a-z0-9]+", with: "-").replacingPattern("^-|-$", with: "")
    }

    static func isLiquid(_ n: String) -> Bool {
        n.has("^(leite|suco|bebida|agua|refrigerante|kefir|iogurte liquido|cha gelado|achocolatado liquido)\\b")
            && !n.has("em po|condensad|creme de leite|doce de")
    }

    static func ceilTo(_ v: Double, _ step: Double) -> Double {
        ((v / step - 1e-9).rounded(.up) * step * 1000).rounded() / 1000
    }

    /// Quantidade para comprar a partir do peso cru em gramas.
    public static func purchaseAmount(_ name: String, rawGrams: Double) -> (amount: Double, unit: ShoppingUnit) {
        let n = normalize(name)
        if n.has("^ovos?\\b") {
            return (max(1, (rawGrams / (n.has("codorna") ? 10 : 50) - 1e-9).rounded(.up)), .un)
        }
        if isLiquid(n) {
            return rawGrams >= 1000 ? (ceilTo(rawGrams / 1000, 0.5), .liter) : (ceilTo(rawGrams, 50), .ml)
        }
        return rawGrams >= 1000 ? (ceilTo(rawGrams / 1000, 0.1), .kg) : (ceilTo(rawGrams, 10), .g)
    }

    // ---------- montar a lista ----------

    /// Itens da semana: soma os pratos × vezes, converte o que é cozido para cru e junta pelo nome de compra.
    public static func buildItems(plan: [ShoppingPlanMeal], meals: [String: SavedMeal], foods: [String: Food]) -> [ShoppingListItem] {
        struct Group { var name: String; var raw = 0.0; var cooked = 0.0; var converted = false; var foodIds: [String] = [] }
        var groups: [String: Group] = [:]
        var order: [String] = []
        for p in plan {
            guard let meal = meals[p.mealId], p.times > 0 else { continue }
            for it in meal.items {
                guard let food = foods[it.foodId], it.grams > 0 else { continue }
                let grams = it.grams * Double(p.times)
                let factor = cookedYield(food.name)
                let name = purchaseName(food.name)
                let k = key(name)
                var g = groups[k] ?? { order.append(k); return Group(name: name) }()
                g.raw += factor.map { grams / $0 } ?? grams
                if factor != nil {
                    g.cooked += grams
                    g.converted = true
                }
                if !g.foodIds.contains(it.foodId) { g.foodIds.append(it.foodId) }
                groups[k] = g
            }
        }
        return order.compactMap { k -> ShoppingListItem? in
            guard let g = groups[k] else { return nil }
            let a = purchaseAmount(g.name, rawGrams: g.raw)
            return ShoppingListItem(id: "gen-\(k)", name: g.name, amount: a.amount, unit: a.unit, category: category(g.name),
                                    foodIds: g.foodIds, cookedGrams: g.converted ? g.cooked.rounded() : nil)
        }.sorted(by: compare)
    }

    /// Gera a lista de novo pelo plano: os itens à mão ficam; marcados e preços seguem nos itens que continuam.
    public static func regenerate(_ prev: ShoppingList?, plan: [ShoppingPlanMeal], meals: [String: SavedMeal],
                                  foods: [String: Food], startDate: String) -> ShoppingList {
        let clean = plan.filter { $0.times > 0 }
        var items: [String: ShoppingListItem] = [:]
        for it in (prev?.items ?? [:]).values where it.manual == true { items[it.id] = it }
        for var it in buildItems(plan: clean, meals: meals, foods: foods) {
            if let old = prev?.items[it.id], old.manual != true {
                it.checked = old.checked
                it.priceBrl = old.priceBrl
            }
            items[it.id] = it
        }
        return ShoppingList(startDate: prev?.startDate ?? startDate, plan: clean, items: items)
    }

    public static func compare(_ a: ShoppingListItem, _ b: ShoppingListItem) -> Bool {
        let all = ShoppingCategory.allCases
        let ca = all.firstIndex(of: a.category) ?? 0, cb = all.firstIndex(of: b.category) ?? 0
        if ca != cb { return ca < cb }
        return a.name.localizedCompare(b.name) == .orderedAscending
    }

    public struct Group: Identifiable, Sendable {
        public var category: ShoppingCategory
        public var items: [ShoppingListItem]
        public var id: ShoppingCategory { category }
    }

    /// Itens por seção do mercado, na ordem das seções.
    public static func grouped(_ list: ShoppingList?) -> [Group] {
        let all = Array((list?.items ?? [:]).values).sorted(by: compare)
        return ShoppingCategory.allCases.compactMap { c in
            let items = all.filter { $0.category == c }
            return items.isEmpty ? nil : Group(category: c, items: items)
        }
    }

    public struct PricePoint: Hashable, Sendable {
        public var date: String
        public var priceBrl: Double
        public var unitPrice: UnitPrice
    }

    // ---------- preços ----------

    public static func formatAmount(_ amount: Double, _ unit: ShoppingUnit) -> String {
        let v = (amount * 100).rounded() / 100
        let s = v == v.rounded() ? String(Int(v)) : String(v).replacingOccurrences(of: ".", with: ",")
        return "\(s) \(unit.rawValue)"
    }

    public static func formatBrl(_ v: Double) -> String {
        let cents = Int((v * 100).rounded())
        let reais = cents / 100, c = abs(cents % 100)
        var digits = String(abs(reais))
        var groups: [String] = []
        while digits.count > 3 {
            groups.insert(String(digits.suffix(3)), at: 0)
            digits = String(digits.dropLast(3))
        }
        groups.insert(digits, at: 0)
        return "R$ \(reais < 0 ? "-" : "")\(groups.joined(separator: ".")),\(c < 10 ? "0" : "")\(c)"
    }

    /// Preço por kg, litro ou unidade.
    public static func unitPrice(_ item: ShoppingListItem) -> UnitPrice? {
        guard let p = item.priceBrl, p > 0, item.amount > 0 else { return nil }
        let base: Double, per: String
        switch item.unit {
        case .g: base = item.amount / 1000; per = "kg"
        case .kg: base = item.amount; per = "kg"
        case .ml: base = item.amount / 1000; per = "L"
        case .liter: base = item.amount; per = "L"
        case .un: base = item.amount; per = "un"
        }
        return UnitPrice(value: (p / base * 100).rounded() / 100, per: per)
    }

    public static func total<C: Collection>(_ items: C) -> Double where C.Element == ShoppingListItem {
        (items.reduce(0) { $0 + max(0, $1.priceBrl ?? 0) } * 100).rounded() / 100
    }

    /// Preços pagos por este item nas semanas guardadas (mais antigo primeiro).
    public static func priceHistory(_ history: [ShoppingWeek], name: String) -> [PricePoint] {
        let k = key(name)
        return history.sorted { $0.startDate < $1.startDate }.compactMap { w in
            guard let it = w.items.first(where: { key($0.name) == k }), let up = unitPrice(it), let p = it.priceBrl else { return nil }
            return PricePoint(date: w.startDate, priceBrl: p, unitPrice: up)
        }
    }

    /// Variação do preço por kg/L/un em relação à última semana em que o item teve preço (em %).
    public static func priceChange(_ history: [ShoppingWeek], item: ShoppingListItem) -> (previous: Double, changePct: Double, per: String)? {
        guard let now = unitPrice(item) else { return nil }
        guard let last = priceHistory(history, name: item.name).last(where: { $0.unitPrice.per == now.per }),
              last.unitPrice.value > 0 else { return nil }
        return (last.unitPrice.value, ((now.value - last.unitPrice.value) / last.unitPrice.value * 1000).rounded() / 10, now.per)
    }

    /// Conclui a compra: guarda a semana no histórico e deixa a lista vazia, com o mesmo plano, para a próxima.
    public static func closeWeek(_ list: ShoppingList, closedAt: String, id: String) -> (week: ShoppingWeek, next: ShoppingList) {
        let items = list.items.values.sorted(by: compare)
        return (ShoppingWeek(id: id, startDate: list.startDate, closedAt: closedAt, items: items, totalBrl: total(items)),
                ShoppingList(startDate: closedAt, plan: list.plan, items: [:]))
    }

    /// Mescla de três vias da lista com a nuvem: itens por id; data e plano como valor único.
    public static func merged(base: ShoppingList?, hasBase: Bool, local: ShoppingList?, remote: ShoppingList?) -> ShoppingList? {
        guard let l = local, let r = remote else {
            // Só um lado tem lista: o app nunca apaga a lista, então fica a que existe.
            return local ?? remote
        }
        return ShoppingList(
            startDate: CloudMerge.value(base: base?.startDate, hasBase: hasBase && base != nil, local: l.startDate, remote: r.startDate),
            plan: CloudMerge.value(base: base?.plan, hasBase: hasBase && base != nil, local: l.plan, remote: r.plan),
            items: CloudMerge.keyed(base: hasBase ? (base?.items ?? [:]) : nil, local: l.items, remote: r.items)
        )
    }
}
