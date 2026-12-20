import Foundation

/// Whey como reserva de proteína: no fim do dia, se a comida não bateu a meta de proteína, o app sugere
/// uma dose de whey (em meias doses de 15 g) para cobrir o que falta. O whey não entra nos pratos salvos.
/// Mesma conta do app Expo (src/domain/proteinTopUp.ts) e do conector (get_protein_gap).
public struct ProteinTopUpSettings: Codable, Equatable, Sendable {
    /// Desligado = nunca sugere.
    public var enabled = true
    /// Horário da checagem, "HH:MM".
    public var checkTime = ProteinTopUp.defaultCheckTime
    /// Whey escolhido. Sem escolha, o app usa o whey cadastrado com mais proteína.
    public var foodId: String?
    /// Só sugere quando faltar mais que isto de proteína (g).
    public var minGapG = ProteinTopUp.defaultMinGap
    /// Dias em que a pessoa tocou "Hoje não" (só os mais recentes ficam).
    public var dismissed: [String] = []

    public init() {}

    enum CodingKeys: String, CodingKey { case enabled, checkTime, foodId, minGapG, dismissed }

    // Campo faltando ou estranho (gravado pelo conector ou pelo app Expo) fica no padrão.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? true
        if let t = try? c.decodeIfPresent(String.self, forKey: .checkTime), ProteinTopUp.minutes(of: t) != nil { checkTime = t }
        if let id = try? c.decodeIfPresent(String.self, forKey: .foodId), !id.isEmpty { foodId = id }
        if let g = try? c.decodeIfPresent(Double.self, forKey: .minGapG), g >= 0, g <= 100 { minGapG = g }
        dismissed = (try? c.decodeIfPresent([String].self, forKey: .dismissed)) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(enabled, forKey: .enabled)
        try c.encode(checkTime, forKey: .checkTime)
        try c.encodeIfPresent(foodId, forKey: .foodId)
        try c.encode(minGapG, forKey: .minGapG)
        if !dismissed.isEmpty { try c.encode(dismissed, forKey: .dismissed) }
    }

    /// Marca "Hoje não" num dia, guardando só os dias mais recentes.
    public mutating func dismiss(_ day: String) {
        dismissed = Array(Set(dismissed + [day])).sorted().suffix(ProteinTopUp.keepDismissed).map { $0 }
    }
}

public enum ProteinTopUp {
    public static let defaultCheckTime = "20:00"
    public static let defaultMinGap = 10.0
    /// Medida prática: 1 dose = 30 g de pó; o passo é meia dose.
    public static let scoop = 30.0
    public static let halfScoop = 15.0
    public static let maxScoops = 2.0
    /// Teto de proteína numa reposição (~40 g).
    public static let maxProtein = 40.0
    /// Refeição em que a dose é registrada.
    public static let meal: Meal = .supper
    /// Registrar o jantar ou a ceia conta como "registrei a última refeição".
    public static let lastMeals: Set<Meal> = [.dinner, .supper]
    static let keepDismissed = 14

    public enum Status: String, Sendable { case met, small, noWhey = "no_whey", suggest, farBelow = "far_below" }

    public struct Result: Equatable, Sendable {
        public var status: Status
        public var gap: Double
        public var grams = 0.0
        public var label = ""
        public var protein = 0.0
        public var kcal = 0
        /// Calorias do dia com a dose.
        public var kcalAfter = 0
        public var overKcal = false
        /// Proteína que ainda falta depois da dose.
        public var remainingGap = 0.0
        public var hasDose: Bool { status == .suggest || status == .farBelow }
    }

    private static func r1(_ x: Double) -> Double { (x * 10).rounded() / 10 }

    /// "HH:MM" → minutos do dia (nil se inválido).
    public static func minutes(of time: String) -> Int? {
        let p = time.split(separator: ":")
        guard p.count == 2, p[0].count == 2, p[1].count == 2, let h = Int(p[0]), let m = Int(p[1]), (0...23).contains(h), (0...59).contains(m) else { return nil }
        return h * 60 + m
    }

    /// Pó de whey (não bebida pronta): nome com whey e bastante proteína por 100 g.
    public static func isWheyPowder(_ f: Food) -> Bool {
        if f.archived == true { return false }
        let n = FoodSearch.normalize(f.name).lowercased()
        return n.has("\\bwhey\\b|proteina do soro|soro de leite") && (f.per100g[.protein] ?? 0) >= 50
    }

    /// Wheys para escolher: os da conta primeiro, depois os genéricos; mais proteína antes.
    public static func options(_ foods: [Food], customIds: Set<String> = []) -> [Food] {
        foods.filter(isWheyPowder).sorted {
            let a = customIds.contains($0.id), b = customIds.contains($1.id)
            if a != b { return a }
            let pa = $0.per100g[.protein] ?? 0, pb = $1.per100g[.protein] ?? 0
            if pa != pb { return pa > pb }
            return $0.name < $1.name
        }
    }

    /// O whey escolhido ou, sem escolha, o melhor da lista.
    public static func pickWhey(_ s: ProteinTopUpSettings, foods: [String: Food], customIds: Set<String> = []) -> Food? {
        if let id = s.foodId, let f = foods[id], f.archived != true { return f }
        return options(Array(foods.values), customIds: customIds).first
    }

    public static func doseLabel(_ grams: Double) -> String {
        let halves = Int((grams / halfScoop).rounded())
        let whole = halves / 2
        let half = halves % 2 == 1
        let words = whole == 0 ? "meia dose" : "\(whole) dose\(whole > 1 ? "s" : "")\(half ? " e meia" : "")"
        return "\(words) (\(Int(grams)) g)"
    }

    /// Maior dose (em meias doses, até 2 doses) que não passa do teto de proteína (5% de folga).
    public static func maxDose(proteinPer100g: Double) -> Double {
        let frac = proteinPer100g / 100
        var g = maxScoops * scoop
        while g > halfScoop && g * frac > maxProtein * 1.05 { g -= halfScoop }
        return g
    }

    public static func suggest(eatenProtein: Double, eatenKcal: Double, targetProtein: Double, targetKcal: Double,
                               whey: Food?, minGap: Double = defaultMinGap) -> Result {
        let gap = r1(max(0, targetProtein - eatenProtein))
        if gap <= 0 { return Result(status: .met, gap: 0) }
        if gap <= minGap { return Result(status: .small, gap: gap) }
        guard let whey, let p100 = whey.per100g[.protein], p100 > 0 else { return Result(status: .noWhey, gap: gap) }
        let needed = gap * 100 / p100
        let grams = min(maxDose(proteinPer100g: p100), max(halfScoop, (needed / halfScoop).rounded() * halfScoop))
        let protein = r1(p100 * grams / 100)
        let kcal = Int(((whey.per100g[.kcal] ?? 0) * grams / 100).rounded())
        let after = Int((eatenKcal + Double(kcal)).rounded())
        return Result(status: gap > maxProtein ? .farBelow : .suggest, gap: gap, grams: grams, label: doseLabel(grams),
                      protein: protein, kcal: kcal, kcalAfter: after, overKcal: targetKcal > 0 && Double(after) > targetKcal,
                      remainingGap: r1(max(0, gap - protein)))
    }

    /// Hora de checar: depois do horário, ou já com o jantar/ceia registrado. Só hoje, ligado e sem "Hoje não".
    public static func isDue(_ s: ProteinTopUpSettings, day: String, today: String, nowMinutes: Int, meals: [Meal]) -> Bool {
        guard s.enabled, day == today, !s.dismissed.contains(day) else { return false }
        return nowMinutes >= (minutes(of: s.checkTime) ?? 20 * 60) || meals.contains { lastMeals.contains($0) }
    }
}
