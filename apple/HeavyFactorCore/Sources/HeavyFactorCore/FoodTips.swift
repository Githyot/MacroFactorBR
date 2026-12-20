import Foundation

/// Dicas de limpeza, armazenamento e preparo, com fonte. Os dados vêm de src/data/foodTips.ts
/// (Resources/food-tips.json, gerado por scripts/export-taco-swift.ts) e a regra repete
/// src/domain/foodTips.ts: mude as duas juntas.
public struct FoodTip: Codable, Hashable, Sendable, Identifiable {
    public struct Source: Codable, Hashable, Sendable {
        public var name: String
        public var url: String
    }
    public struct Match: Codable, Hashable, Sendable {
        public var first: [String]?
        public var categories: [String]?
        public var none: [String]?
    }

    public var id: String
    /// limpeza, armazenamento, preparo ou atencao.
    public var kind: String
    public var title: String
    public var text: String
    public var sources: [Source]
    public var match: Match

    public var kindLabel: String {
        switch kind {
        case "limpeza": "Limpeza"
        case "armazenamento": "Armazenamento"
        case "preparo": "Preparo"
        default: "Atenção"
        }
    }

    public var symbol: String {
        switch kind {
        case "limpeza": "drop"
        case "armazenamento": "refrigerator"
        case "preparo": "frying.pan"
        default: "exclamationmark.triangle"
        }
    }
}

public enum FoodTips {
    public static let all: [FoodTip] = {
        guard let url = Bundle.module.url(forResource: "food-tips", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([FoodTip].self, from: data)) ?? []
    }()

    /// Nome como na busca do app Expo: sem acento, minúsculo, pontuação vira espaço.
    static func normalized(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .lowercased()
            .replacingOccurrences(of: #"[,.;()/-]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    public static func tips(for food: Food, in tips: [FoodTip] = all) -> [FoodTip] {
        if food.kind == .supplement || food.kind == .recipe { return [] }
        let name = normalized(food.name)
        let first = name.split(separator: " ").first.map(String.init) ?? ""
        return tips.filter { t in
            let byName = t.match.first?.contains(first) ?? false
            let byCategory = food.category.map { t.match.categories?.contains($0) ?? false } ?? false
            guard byName || byCategory else { return false }
            return !(t.match.none ?? []).contains { name.contains($0) }
        }
    }
}
