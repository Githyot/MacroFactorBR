import Foundation

/// Preparo em que a pessoa pesou o alimento (peso cru × pronto).
/// O fator de rendimento é pronto ÷ cru e só converte água; óleo e tempero ficam para os pratos em lote.
/// O mesmo quadro existe no Expo (src/domain/preparation.ts) e no conector: mude os três juntos.
public enum Preparation: String, Codable, CaseIterable, Identifiable, Sendable {
    case raw, boiled, roasted, grilled
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .raw: "cru"
        case .boiled: "cozido em água"
        case .roasted: "airfryer/assado"
        case .grilled: "grelhado/refogado"
        }
    }

    /// Nome da medida na tela de porção: "g pronto – airfryer/assado" ou "g cru".
    public var portionName: String { self == .raw ? "g cru" : "g pronto – \(label)" }

    public static func from(portionName: String?) -> Preparation? {
        allCases.first { $0.portionName == portionName }
    }

    /// Fatores medidos de um alimento, por preparo (chave = rawValue, como no JSON).
    public typealias Measured = [String: Double]

    private enum Group { case grain, meat, veg }

    private static let processed = #"farinha|fecula|farofa|chips|industrializad|nhoque|pure|\bpao\b|bolo|biscoito|empanad|nugget|enlatad|conserva|defumad|presunto|salsicha|mortadela|peito de peru|instantaneo|frit|sopa|creme|\bpo\b|polenta|pamonha|amido"#
    private static let grain = #"arroz|macarrao|espaguete|talharim|penne|lasanha|feijao|lentilha|grao de bico|ervilha seca|quinoa"#
    private static let meat = #"frango|galinha|\bperu\b|carne|patinho|alcatra|contra file|file mignon|maminha|picanha|acem|coxao|musculo|bovin|porco|suin|lombo|pernil|peixe|tilapia|salmao|merluza|pescada|sardinha|camarao|hamburguer|linguica"#
    private static let veg = #"batata|mandioca|aipim|macaxeira|inhame|\bcara\b|abobora|abobrinha|cenoura|beterraba|brocolis|couve flor|berinjela|chuchu|vagem|legume|mandioquinha"#
    // Grãos cozidos absorvem água (rendem mais que o cru).
    private static let grainBoiled: [(String, Double)] = [
        ("arroz", 2.8), ("macarrao|espaguete|talharim|penne|lasanha", 2.4), ("quinoa", 2.7),
        ("feijao|lentilha|grao de bico|ervilha seca", 2.5),
    ]

    /// Igual ao normalizeSearch do Expo: sem acento, minúsculas, pontuação vira espaço.
    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
            .replacingOccurrences(of: #"[,.;()/-]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func has(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func group(_ food: Food) -> Group? {
        if let k = food.kind, k != .food { return nil }
        if food.source == .recipe { return nil }
        let n = normalize(food.name)
        if has(n, processed) { return nil }
        if has(n, grain) { return .grain }
        if has(n, meat) { return .meat }
        if has(n, veg) { return .veg }
        return nil
    }

    /// Em que preparo o alimento foi cadastrado ("Batata, doce, cozida" → cozido; "patinho grelhado" → grelhado).
    public static func base(of food: Food) -> Preparation {
        let n = normalize(food.name)
        if has(n, "cozid|ensopad|escaldad") { return .boiled }
        if has(n, "assad|airfryer|forno|tostad") { return .roasted }
        if has(n, "grelhad|refogad|chapa|braseado|saute") { return .grilled }
        return .raw
    }

    /// Fator padrão (pronto ÷ cru) do preparo, ou nil se não fizer sentido para o alimento.
    public static func defaultFactor(_ food: Food, _ prep: Preparation) -> Double? {
        if prep == .raw { return 1 }
        guard let g = group(food) else { return nil }
        let n = normalize(food.name)
        switch g {
        case .grain: return prep == .boiled ? grainBoiled.first { has(n, $0.0) }?.1 : nil
        case .meat: return 0.7
        case .veg:
            // Cozidos em água quase não mudam; na airfryer perdem uns 30% de água.
            switch prep {
            case .boiled: return 1
            case .roasted: return 0.7
            default: return nil
            }
        }
    }

    /// Fator do preparo: o medido pela pessoa vale mais que o padrão.
    public static func factor(_ food: Food, _ prep: Preparation, measured: Measured = [:]) -> Double? {
        if prep == .raw { return 1 }
        if let own = measured[prep.rawValue], own > 0 { return own }
        return defaultFactor(food, prep)
    }

    /// Gramas de referência (como o alimento foi cadastrado) por grama pesado pronto nesse preparo.
    public static func gramsPerPreparedGram(_ food: Food, _ prep: Preparation, measured: Measured = [:]) -> Double? {
        guard let fb = factor(food, base(of: food), measured: measured), let fp = factor(food, prep, measured: measured),
              fb > 0, fp > 0 else { return nil }
        return fb / fp
    }

    /// Peso pesado no preparo → peso de referência (o que vai para o diário).
    public static func referenceGrams(_ food: Food, _ prep: Preparation, grams: Double, measured: Measured = [:]) -> Double? {
        gramsPerPreparedGram(food, prep, measured: measured).map { (grams * $0 * 10).rounded() / 10 }
    }

    public struct Option: Hashable, Sendable, Identifiable {
        public var prep: Preparation
        public var factor: Double
        public var measured: Bool
        public var isBase: Bool
        public var gramsPerGram: Double
        public var id: String { prep.rawValue }
    }

    /// Preparos que o alimento aceita, com o fator e se foi medido. Vazio se não há o que converter.
    public static func options(for food: Food, measured: Measured = [:]) -> [Option] {
        let b = base(of: food)
        let out: [Option] = allCases.compactMap { p in
            guard let f = factor(food, p, measured: measured), let k = gramsPerPreparedGram(food, p, measured: measured) else { return nil }
            return Option(prep: p, factor: f, measured: measured[p.rawValue] != nil, isBase: p == b, gramsPerGram: k)
        }
        return out.count > 1 ? out : []
    }

    /// Medidas "g pronto – …" da tela de porção. Ficam de fora o preparo cadastrado e os que dão o mesmo peso.
    public static func portions(for food: Food, measured: Measured = [:]) -> [FoodPortion] {
        options(for: food, measured: measured)
            .filter { !$0.isBase && abs($0.gramsPerGram - 1) > 0.005 }
            .map { FoodPortion($0.prep.portionName, ($0.gramsPerGram * 10000).rounded() / 10000) }
    }

    /// Fator medido: pesou cru e pronto uma vez.
    public static func measuredFactor(raw: Double, cooked: Double) -> Double? {
        guard raw > 0, cooked > 0 else { return nil }
        return (cooked / raw * 1000).rounded() / 1000
    }
}
