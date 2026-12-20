import Foundation

/// Medida caseira de um alimento: "1 unidade = 50 g".
public struct FoodPortion: Codable, Hashable, Sendable, Identifiable {
    public var name: String
    public var grams: Double
    public var id: String { name }

    public init(_ name: String, _ grams: Double) {
        self.name = name
        self.grams = grams
    }

    public static let gram = FoodPortion("g", 1)
    public static let ounce = FoodPortion("oz", 28.35)
    public static let milliliter = FoodPortion("ml", 1)

}

/// Lê quantidades digitadas como "2", "1,5", "1/2" ou "1 1/2".
public enum QuantityParser {
    public static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty else { return nil }
        var total = 0.0
        for part in t.split(separator: " ") {
            if part.contains("/") {
                let f = part.split(separator: "/")
                guard f.count == 2, let a = Double(f[0]), let b = Double(f[1]), b != 0 else { return nil }
                total += a / b
            } else {
                guard let v = Double(part) else { return nil }
                total += v
            }
        }
        return total > 0 ? total : nil
    }
}

/// Porções caseiras (unidade, fatia, colher, concha, copo…) para os alimentos da TACO e afins.
/// Valores médios de tabelas de medidas caseiras brasileiras; a pessoa sempre pode ajustar em gramas.
public enum FoodPortions {
    private struct Rule {
        var all: [String]
        var none: [String] = []
        var portions: [FoodPortion]
    }

    private static func p(_ name: String, _ g: Double) -> FoodPortion { FoodPortion(name, g) }

    // A primeira regra que casar vale. Palavras sem acento e em minúsculas.
    private static let rules: [Rule] = [
        // Ovos
        Rule(all: ["ovo", "codorna"], portions: [p("unidade", 10)]),
        Rule(all: ["ovo", "clara"], portions: [p("clara", 33)]),
        Rule(all: ["ovo", "gema"], portions: [p("gema", 17)]),
        Rule(all: ["ovo", "galinha"], portions: [p("unidade", 50), p("unidade grande", 60)]),
        // Pães, biscoitos, massas
        Rule(all: ["pao", "frances"], portions: [p("unidade", 50), p("meia unidade", 25)]),
        Rule(all: ["pao", "queijo"], portions: [p("unidade pequena", 20), p("unidade média", 40)]),
        Rule(all: ["pao", "forma"], portions: [p("fatia", 25)]),
        Rule(all: ["pao", "doce"], portions: [p("unidade", 50)]),
        Rule(all: ["pao"], portions: [p("fatia", 25), p("unidade", 50)]),
        Rule(all: ["torrada"], portions: [p("unidade", 8)]),
        Rule(all: ["biscoito", "cream cracker"], portions: [p("unidade", 6)]),
        Rule(all: ["biscoito", "maisena"], portions: [p("unidade", 5)]),
        Rule(all: ["biscoito", "recheado"], portions: [p("unidade", 15)]),
        Rule(all: ["biscoito", "wafer"], portions: [p("unidade", 8)]),
        Rule(all: ["biscoito"], portions: [p("unidade", 6)]),
        Rule(all: ["tapioca"], portions: [p("unidade", 80), p("colher de sopa (goma)", 15)]),
        Rule(all: ["cuscuz"], portions: [p("fatia", 70), p("colher de sopa", 20)]),
        Rule(all: ["macarrao", "cru"], portions: [p("porção (80 g cru)", 80)]),
        Rule(all: ["macarrao"], portions: [p("pegador", 110), p("colher de servir", 50)]),
        Rule(all: ["arroz", "cru"], portions: [p("colher de sopa", 15), p("xícara", 180)]),
        Rule(all: ["arroz"], portions: [p("colher de sopa", 25), p("colher de servir", 45), p("escumadeira", 90)]),
        Rule(all: ["aveia"], portions: [p("colher de sopa", 10), p("xícara", 80)]),
        Rule(all: ["granola"], portions: [p("colher de sopa", 10), p("xícara", 100)]),
        Rule(all: ["farinha"], portions: [p("colher de sopa", 12), p("xícara", 120)]),
        Rule(all: ["milho", "verde"], portions: [p("colher de sopa", 20), p("espiga", 100)]),
        Rule(all: ["pipoca"], portions: [p("xícara", 10)]),
        // Leguminosas
        Rule(all: ["feijao", "cru"], portions: [p("colher de sopa", 13)]),
        Rule(all: ["feijao", "tropeiro"], portions: [p("colher de sopa", 20), p("colher de servir", 70)]),
        Rule(all: ["feijao"], portions: [p("concha", 86), p("colher de sopa", 20)]),
        Rule(all: ["lentilha"], portions: [p("concha", 80), p("colher de sopa", 20)]),
        Rule(all: ["grao-de-bico"], portions: [p("colher de sopa", 20), p("concha", 80)]),
        Rule(all: ["soja"], portions: [p("colher de sopa", 15)]),
        // Leite e derivados
        Rule(all: ["leite", "condensado"], portions: [p("colher de sopa", 20)]),
        Rule(all: ["leite", "po"], portions: [p("colher de sopa", 10)]),
        Rule(all: ["leite"], portions: [p("copo (200 ml)", 206), p("xícara (240 ml)", 247), p("colher de sopa", 15)]),
        Rule(all: ["iogurte"], portions: [p("pote (170 g)", 170), p("copo (200 ml)", 200)]),
        Rule(all: ["requeijao"], portions: [p("colher de sopa", 30)]),
        Rule(all: ["queijo", "parmesao"], portions: [p("colher de sopa (ralado)", 6)]),
        Rule(all: ["queijo", "minas", "frescal"], portions: [p("fatia", 30)]),
        Rule(all: ["queijo", "cottage"], portions: [p("colher de sopa", 20)]),
        Rule(all: ["queijo"], portions: [p("fatia", 20)]),
        Rule(all: ["creme de leite"], portions: [p("colher de sopa", 15)]),
        Rule(all: ["whey"], portions: [p("scoop (30 g)", 30), p("meio scoop", 15)]),
        Rule(all: ["albumina"], portions: [p("colher de sopa", 10)]),
        // Gorduras e doces
        Rule(all: ["manteiga"], portions: [p("ponta de faca", 5), p("colher de chá", 5), p("colher de sopa", 10)]),
        Rule(all: ["margarina"], portions: [p("ponta de faca", 5), p("colher de sopa", 10)]),
        Rule(all: ["azeite"], portions: [p("colher de sopa", 13), p("colher de chá", 4), p("fio (5 ml)", 5)]),
        Rule(all: ["oleo"], portions: [p("colher de sopa", 13), p("colher de chá", 4)]),
        Rule(all: ["maionese"], portions: [p("colher de sopa", 15)]),
        Rule(all: ["acucar"], portions: [p("colher de chá", 5), p("colher de sopa", 12)]),
        Rule(all: ["mel"], none: ["melancia", "melao", "melado"], portions: [p("colher de sopa", 20), p("colher de chá", 7)]),
        Rule(all: ["melado"], portions: [p("colher de sopa", 20)]),
        Rule(all: ["doce de leite"], portions: [p("colher de sopa", 20)]),
        Rule(all: ["achocolatado"], portions: [p("colher de sopa", 10)]),
        Rule(all: ["chocolate"], portions: [p("quadradinho", 5), p("barra pequena (25 g)", 25)]),
        Rule(all: ["geleia"], portions: [p("colher de sopa", 20)]),
        // Café e bebidas
        Rule(all: ["cafe", "po"], portions: [p("colher de sopa", 6)]),
        Rule(all: ["cafe"], portions: [p("xícara (50 ml)", 50), p("caneca (200 ml)", 200)]),
        Rule(all: ["suco"], portions: [p("copo (200 ml)", 200), p("copo (300 ml)", 300)]),
        Rule(all: ["refrigerante"], portions: [p("lata (350 ml)", 350), p("copo (200 ml)", 200)]),
        Rule(all: ["cerveja"], portions: [p("lata (350 ml)", 350), p("long neck (355 ml)", 355)]),
        Rule(all: ["vinho"], portions: [p("taça (150 ml)", 150)]),
        // Nozes e sementes
        Rule(all: ["castanha-do-brasil"], portions: [p("unidade", 4)]),
        Rule(all: ["castanha-de-caju"], portions: [p("unidade", 2.5), p("punhado (30 g)", 30)]),
        Rule(all: ["amendoa"], portions: [p("unidade", 1.2), p("punhado (30 g)", 30)]),
        Rule(all: ["noz"], portions: [p("unidade", 5)]),
        Rule(all: ["pasta de amendoim"], portions: [p("colher de sopa", 15), p("colher de chá", 5)]),
        Rule(all: ["amendoim"], portions: [p("colher de sopa", 15), p("punhado (30 g)", 30)]),
        Rule(all: ["chia"], portions: [p("colher de sopa", 10)]),
        Rule(all: ["linhaca"], portions: [p("colher de sopa", 10)]),
        Rule(all: ["gergelim"], portions: [p("colher de sopa", 9)]),
        // Frutas (parte comestível)
        Rule(all: ["banana", "doce"], portions: [p("unidade", 30)]),
        Rule(all: ["banana", "prata"], portions: [p("unidade", 70)]),
        Rule(all: ["banana", "nanica"], portions: [p("unidade", 90)]),
        Rule(all: ["banana", "terra"], portions: [p("unidade", 150)]),
        Rule(all: ["banana"], portions: [p("unidade", 80)]),
        Rule(all: ["maca"], none: ["banana"], portions: [p("unidade", 130), p("unidade pequena", 90)]),
        Rule(all: ["pera"], portions: [p("unidade", 130)]),
        Rule(all: ["laranja", "suco"], portions: [p("copo (200 ml)", 200)]),
        Rule(all: ["laranja"], portions: [p("unidade", 140)]),
        Rule(all: ["tangerina"], portions: [p("unidade", 135)]),
        Rule(all: ["mexerica"], portions: [p("unidade", 135)]),
        Rule(all: ["mamao", "papaia"], portions: [p("meia unidade", 155), p("fatia", 100)]),
        Rule(all: ["mamao"], portions: [p("fatia", 170)]),
        Rule(all: ["manga"], portions: [p("unidade", 200), p("fatia", 80)]),
        Rule(all: ["abacaxi"], portions: [p("fatia", 75)]),
        Rule(all: ["melancia"], portions: [p("fatia", 200)]),
        Rule(all: ["melao"], portions: [p("fatia", 115)]),
        Rule(all: ["morango"], portions: [p("unidade", 12), p("xícara", 150)]),
        Rule(all: ["uva", "suco"], portions: [p("copo (200 ml)", 200)]),
        Rule(all: ["uva"], portions: [p("bago", 6), p("cacho pequeno", 170)]),
        Rule(all: ["abacate"], portions: [p("colher de sopa", 30), p("meia unidade", 200)]),
        Rule(all: ["kiwi"], portions: [p("unidade", 75)]),
        Rule(all: ["goiaba"], portions: [p("unidade", 170)]),
        Rule(all: ["caqui"], portions: [p("unidade", 110)]),
        Rule(all: ["pessego"], portions: [p("unidade", 110)]),
        Rule(all: ["ameixa"], portions: [p("unidade", 40)]),
        Rule(all: ["limao"], portions: [p("unidade", 70)]),
        Rule(all: ["acai"], portions: [p("tigela (300 g)", 300), p("colher de sopa", 20)]),
        // Verduras, legumes e tubérculos
        Rule(all: ["alface"], portions: [p("folha", 10), p("prato de sobremesa", 30)]),
        Rule(all: ["rucula"], portions: [p("prato de sobremesa", 25)]),
        Rule(all: ["tomate"], none: ["extrato", "molho", "pure"], portions: [p("unidade", 100), p("fatia", 15)]),
        Rule(all: ["tomate"], portions: [p("colher de sopa", 15)]),
        Rule(all: ["cenoura"], portions: [p("unidade", 80), p("colher de sopa (ralada)", 12)]),
        Rule(all: ["brocolis"], portions: [p("ramo", 30), p("colher de sopa", 15)]),
        Rule(all: ["couve-flor"], portions: [p("ramo", 30)]),
        Rule(all: ["couve"], portions: [p("colher de sopa", 15)]),
        Rule(all: ["cebola"], portions: [p("unidade", 90), p("colher de sopa (picada)", 15)]),
        Rule(all: ["alho"], portions: [p("dente", 4)]),
        Rule(all: ["pepino"], portions: [p("unidade", 200), p("fatia", 10)]),
        Rule(all: ["abobrinha"], portions: [p("colher de sopa", 30)]),
        Rule(all: ["beterraba"], portions: [p("unidade", 100), p("colher de sopa (ralada)", 15)]),
        Rule(all: ["batata", "chips"], portions: [p("pacote pequeno (25 g)", 25)]),
        Rule(all: ["batata", "frita"], portions: [p("porção pequena (80 g)", 80)]),
        Rule(all: ["batata", "doce"], portions: [p("unidade média", 150), p("colher de sopa", 40)]),
        Rule(all: ["batata"], portions: [p("unidade média", 140), p("colher de sopa", 30)]),
        Rule(all: ["mandioca"], portions: [p("pedaço", 100)]),
        Rule(all: ["inhame"], portions: [p("unidade", 100)]),
        Rule(all: ["pure"], portions: [p("colher de sopa", 30)]),
        // Carnes e peixes
        Rule(all: ["frango", "coxa"], portions: [p("unidade", 90)]),
        Rule(all: ["frango", "sobrecoxa"], portions: [p("unidade", 100)]),
        Rule(all: ["frango", "asa"], portions: [p("unidade", 40)]),
        Rule(all: ["frango", "peito"], portions: [p("filé", 100), p("filé grande", 150)]),
        Rule(all: ["moido"], portions: [p("colher de sopa", 25), p("colher de servir", 60)]),
        Rule(all: ["almondega"], portions: [p("unidade", 30)]),
        Rule(all: ["hamburguer"], portions: [p("unidade", 56)]),
        Rule(all: ["salsicha"], portions: [p("unidade", 50)]),
        Rule(all: ["linguica"], portions: [p("gomo", 60)]),
        Rule(all: ["presunto"], portions: [p("fatia", 15)]),
        Rule(all: ["peito de peru"], portions: [p("fatia", 15)]),
        Rule(all: ["mortadela"], portions: [p("fatia", 15)]),
        Rule(all: ["atum", "conserva"], portions: [p("lata (120 g)", 120), p("colher de sopa", 20)]),
        Rule(all: ["sardinha"], portions: [p("unidade", 30), p("lata (84 g)", 84)]),
        Rule(all: ["camarao"], portions: [p("unidade", 10), p("colher de sopa", 20)]),
        Rule(all: ["file"], portions: [p("filé", 120)]),
        Rule(all: ["carne"], portions: [p("bife médio", 100), p("pedaço pequeno", 50)]),
        Rule(all: ["frango"], portions: [p("pedaço", 100)]),
    ]

    // Frutas pesadas inteiras: parte comestível do peso com casca, caroço ou miolo.
    // Fontes: FAO, Food Composition Table for Use in East Asia, coluna "Refuse in A.P."
    // (https://www.fao.org/3/x5557e/x5557e0l.htm); maçã e abacaxi pelo USDA ERS.
    // O mesmo quadro existe no Expo e no conector (src/domain/measures.ts): mude os dois juntos.
    private static let wholeFruit: [(String, Double)] = [
        ("banana", 0.71), ("laranja", 0.72), ("tangerina", 0.71), ("mexerica", 0.71), ("bergamota", 0.71),
        ("maca", 0.9), ("abacaxi", 0.51), ("melancia", 0.53), ("melao", 0.56), ("mamao", 0.66), ("manga", 0.62),
        ("abacate", 0.68), ("pessego", 0.88), ("ameixa", 0.94), ("goiaba", 0.78), ("caqui", 0.8), ("jaca", 0.55),
    ]
    private static let processed = #"suco|polpa|doce|calda|geleia|desidrat|passa|chips|seca|nectar|refresco|sorvete|iogurte|bolo|torta|vitamina|cozid|frit|enlatad|cristaliz|farinha|vinagre|bebida|sabor|peruana|\bpo\b"#

    /// Medida para registrar a fruta pesada inteira: o app desconta a casca.
    public static let wholeFruitName = "g com casca (pesei inteira)"

    /// Fração comestível de uma fruta fresca pesada inteira, ou nil se não for o caso.
    public static func edibleFraction(for food: Food) -> Double? {
        if let k = food.kind, k != .food { return nil }
        let name = fold(food.name).replacingOccurrences(of: #"[,.;()/-]+"#, with: " ", options: .regularExpression)
        if name.range(of: processed, options: .regularExpression) != nil { return nil }
        let first = name.split(separator: " ").first.map(String.init) ?? ""
        return wholeFruit.first { $0.0 == first }?.1
    }

    /// Porções sugeridas por categoria quando nenhuma regra casar.
    private static func byCategory(_ category: String?) -> [FoodPortion] {
        guard let c = category?.lowercased() else { return [] }
        if c.hasPrefix("bebidas") { return [p("copo (200 ml)", 200)] }
        if c.hasPrefix("pescados") { return [p("filé", 120)] }
        if c.hasPrefix("carnes") { return [p("bife médio", 100)] }
        if c.hasPrefix("gorduras") { return [p("colher de sopa", 13)] }
        if c.hasPrefix("produtos açucarados") { return [p("colher de sopa", 20)] }
        if c.hasPrefix("cereais") || c.hasPrefix("leguminosas") || c.hasPrefix("verduras") { return [p("colher de sopa", 20)] }
        return []
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
    }

    /// Porções do alimento: a porção do rótulo (se houver), as caseiras e por último grama.
    public static func portions(for food: Food) -> [FoodPortion] {
        var out: [FoodPortion] = []
        if let s = food.servingGrams, s > 0 {
            out.append(FoodPortion(food.servingDescription.flatMap { $0.isEmpty ? nil : $0 } ?? "porção (\(formatNumber(s)) g)", s))
        }
        let name = fold(food.name)
        if let own = food.portions, !own.isEmpty {
            out += own
        } else if let rule = rules.first(where: { r in r.all.allSatisfy(name.contains) && !r.none.contains(where: name.contains) }) {
            out += rule.portions
        } else {
            out += byCategory(food.category)
        }
        if let f = edibleFraction(for: food) { out.append(FoodPortion(wholeFruitName, f)) }
        var seen = Set<String>()
        out = out.filter { seen.insert($0.name).inserted && $0.grams > 0 }
        // Bebidas: ml (1 ml ≈ 1 g) no lugar de onça.
        // A TBCA põe "copo (200 mL)" até em abacate: aí só a categoria decide se é bebida.
        let liquid = food.source == .tbca ? (food.category.map { fold($0).hasPrefix("bebidas") } ?? false)
                                          : isLiquid(food, portions: out)
        if liquid { return out + [.milliliter, .gram] }
        return out + [.gram, .ounce]
    }

    /// Bebida (refrigerante, suco, leite…): alguma medida ou o rótulo fala em ml/litro.
    public static func isLiquid(_ food: Food) -> Bool {
        if food.source == .tbca { return food.category.map { fold($0).hasPrefix("bebidas") } ?? false }
        let base = food.servingGrams.map { [FoodPortion(food.servingDescription ?? "", $0)] } ?? []
        return isLiquid(food, portions: base + (rules.first { r in
            let n = fold(food.name)
            return r.all.allSatisfy(n.contains) && !r.none.contains(where: n.contains)
        }?.portions ?? byCategory(food.category)))
    }

    static func isLiquid(_ food: Food, portions: [FoodPortion]) -> Bool {
        let text = fold(([food.servingDescription ?? ""] + portions.map(\.name)).joined(separator: " "))
        return text.range(of: #"\d\s*ml\b|\bml\b|\blitro|\d\s*l\b"#, options: .regularExpression) != nil
            || (food.category.map { fold($0).hasPrefix("bebidas") } ?? false)
    }
}
