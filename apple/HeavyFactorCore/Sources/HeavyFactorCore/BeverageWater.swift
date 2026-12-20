import Foundation

/// Água que vem das bebidas registradas no diário (refrigerante, café, chá, suco, leite…).
///
/// A EFSA (2010) conta como ingestão de água "a água de bebida e as bebidas de todo tipo"; café e chá
/// hidratam como a água (Maughan et al. 2016, Beverage Hydration Index, Am J Clin Nutr; Killer et al. 2014,
/// PLoS One). Bebida alcoólica fica de fora (o álcool aumenta a diurese).
/// O teor de água (g por 100 g) é o da USDA FoodData Central (SR Legacy) e da TACO (umidade).
/// 1 g de bebida ≈ 1 ml. A mesma regra está em supabase/functions/mcp/tools.ts (beverageKind, conector): mude os dois juntos.
public enum BeverageWater {
    public struct Kind: Sendable, Equatable {
        public var label: String
        /// Gramas de água em 100 g da bebida.
        public var waterPer100g: Double
    }

    /// Palavras que tiram o alimento da conta: pó, álcool, doces e pratos feitos com a bebida.
    static let excluded: Set<String> = [
        "po", "solido", "condensado", "creme", "doce", "pudim", "bolo", "torta", "mousse", "sorvete", "biscoito",
        "pao", "arroz", "tablete", "cubo", "granulado", "barra", "capsula", "grao", "graos", "folha", "folhas",
        "cerveja", "chope", "vinho", "vodka", "whisky", "uisque", "cachaca", "aguardente", "gin", "rum", "licor",
        "caipirinha", "drink", "espumante", "sake", "tequila", "chocolate", "bolacha", "bicarbonato", "erva", "conserva",
    ]

    static func tokens(_ name: String) -> [String] {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        return folded.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Tipo de bebida pelo nome do alimento, ou nil se não for bebida (ou se não conta como água).
    public static func kind(name: String) -> Kind? {
        let t = tokens(name)
        let has = Set(t)
        if !has.isDisjoint(with: excluded) { return nil }
        func any(_ words: String...) -> Bool { words.contains { has.contains($0) } }
        let phrase = " " + t.joined(separator: " ") + " "
        func contains(_ p: String) -> Bool { phrase.contains(" \(p) ") }
        let sugarFree = any("zero", "diet") || contains("sem acucar")

        if any("refrigerante", "refri", "pepsi", "fanta", "sprite", "soda", "schweppes", "tonica", "kuat", "sukita", "dolly")
            || contains("coca cola") || has.contains("coca") || (has.contains("guarana") && !has.contains("natural")) {
            if any("tonica") { return Kind(label: "Água tônica", waterPer100g: 91) }
            return sugarFree ? Kind(label: "Refrigerante zero", waterPer100g: 99) : Kind(label: "Refrigerante", waterPer100g: 89)
        }
        if any("isotonico", "isotonica", "gatorade", "powerade") { return Kind(label: "Isotônico", waterPer100g: 94) }
        if any("energetico", "monster") || contains("red bull") { return Kind(label: "Energético", waterPer100g: 89) }
        if any("kombucha") { return Kind(label: "Kombucha", waterPer100g: 96) }
        if has.contains("coco") && has.contains("agua") { return Kind(label: "Água de coco", waterPer100g: 95) }
        if any("cafe", "espresso", "expresso", "cappuccino", "capuccino", "latte", "coado") {
            if any("leite", "cappuccino", "capuccino", "latte") { return Kind(label: "Café com leite", waterPer100g: 90) }
            if any("espresso", "expresso") { return Kind(label: "Café espresso", waterPer100g: 98) }
            return Kind(label: "Café", waterPer100g: 99)
        }
        if any("cha", "mate", "chimarrao", "terere", "infusao") { return Kind(label: "Chá", waterPer100g: 99.7) }
        if any("suco", "nectar", "limonada", "refresco") || contains("caldo de cana") || contains("cana caldo de") {
            return Kind(label: "Suco", waterPer100g: 88)
        }
        if any("kefir", "achocolatado", "toddynho") || contains("bebida lactea") || contains("leite fermentado")
            || contains("iogurte liquido") || contains("iogurte para beber") {
            return Kind(label: "Bebida láctea", waterPer100g: 83)
        }
        // "Leite" e "Água" só no começo do nome: "Atum em água" e "Chocolate ao leite" não são bebidas.
        let first = t.first ?? ""
        if (first == "leite" || contains("leite de vaca") || contains("leite integral") || contains("leite desnatado")
            || contains("leite semidesnatado")) && !has.contains("coco") {
            if any("amendoa", "aveia", "soja", "arroz", "castanha", "vegetal") { return Kind(label: "Leite vegetal", waterPer100g: 92) }
            if any("desnatado", "semidesnatado") { return Kind(label: "Leite", waterPer100g: 90) }
            return Kind(label: "Leite", waterPer100g: 88)
        }
        if contains("bebida vegetal") { return Kind(label: "Leite vegetal", waterPer100g: 92) }
        if first == "agua" { return Kind(label: "Água", waterPer100g: 100) }
        return nil
    }

    /// ml de água em `grams` da bebida (0 se não for bebida).
    public static func ml(name: String, grams: Double) -> Double {
        guard let k = kind(name: name), grams > 0 else { return 0 }
        return grams * k.waterPer100g / 100
    }

    public struct Drink: Sendable, Equatable {
        public var name: String
        public var label: String
        public var ml: Double
    }

    /// Bebidas de um dia do diário, na ordem do diário. `name` devolve o nome do alimento pelo id.
    public static func drinks(_ entries: [DiaryEntry], name: (String) -> String?) -> [Drink] {
        entries.compactMap { e in
            guard let n = name(e.foodId), let k = kind(name: n) else { return nil }
            let ml = e.grams * k.waterPer100g / 100
            return ml > 0 ? Drink(name: n, label: k.label, ml: ml) : nil
        }
    }

    public static let reason = """
    As bebidas do diário contam como água pelo teor de água de cada uma (USDA FoodData Central e TACO): \
    refrigerante ≈ 89%, zero ≈ 99%, café e chá ≈ 99%, suco ≈ 88%, leite ≈ 88–90%, água de coco ≈ 95%. \
    Café e chá hidratam como a água (Maughan et al. 2016; Killer et al. 2014). Bebidas alcoólicas não contam.
    """
}
