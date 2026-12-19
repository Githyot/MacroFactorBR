import Foundation

/// Explicação própria de um exercício (estilo do guia de treino do HP), em português e inglês.
public struct ExerciseGuide: Codable, Hashable, Sendable {
    /// Ajuste da máquina / posição inicial.
    public var setup: [String]
    /// Execução.
    public var steps: [String]
    /// Erros comuns.
    public var mistakes: [String]?
    /// Dica (progressão, aquecimento, variação).
    public var tip: String?
}

public enum GuideLanguage: String, Codable, CaseIterable, Sendable {
    case pt, en

    /// Idioma do aparelho: inglês se o iPhone estiver em inglês, senão português.
    public static var device: GuideLanguage {
        (Locale.preferredLanguages.first ?? "pt").hasPrefix("en") ? .en : .pt
    }
}

struct GuidesFile: Decodable {
    var guides: [String: [String: ExerciseGuide]]
    var edb: [String: String]
    var rules: [String: [String]]
}

extension TrainingLibrary {
    static let guidesFile: GuidesFile? = {
        guard let url = Bundle.module.url(forResource: "exercise-guides", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(GuidesFile.self, from: data)
    }()

    /// Nossa explicação do exercício no idioma pedido (nil se ainda não escrevemos uma).
    public static func guide(_ exerciseId: String, _ lang: GuideLanguage) -> ExerciseGuide? {
        guidesFile?.guides[exerciseId]?[lang.rawValue]
    }

    /// Regras gerais do treino (dupla progressão, RPE, cadência, aquecimento…).
    public static func trainingRules(_ lang: GuideLanguage) -> [String] {
        guidesFile?.rules[lang.rawValue] ?? []
    }

    /// Termo de busca no ExerciseDB para achar a animação do exercício.
    public static func animationQuery(_ exerciseId: String) -> String? {
        guidesFile?.edb[exerciseId]
    }
}

/// Animações do ExerciseDB (API gratuita v1). O app baixa na hora; nada fica no repositório.
public enum ExerciseDB {
    public static let base = "https://oss.exercisedb.dev/api/v1"

    public struct Item: Codable, Hashable, Sendable, Identifiable {
        public var exerciseId: String
        public var name: String
        public var gifUrl: String
        public var id: String { exerciseId }
    }

    struct SearchResponse: Decodable { var data: [Item] }

    public static func searchURL(_ query: String) -> URL? {
        var c = URLComponents(string: base + "/exercises/search")
        c?.queryItems = [URLQueryItem(name: "search", value: query)]
        return c?.url
    }

    public static func decodeSearch(_ data: Data) -> [Item] {
        (try? JSONDecoder().decode(SearchResponse.self, from: data))?.data ?? []
    }

    static func tokens(_ s: String) -> Set<String> {
        let cleaned = s.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " }
        return Set(String(cleaned).split(separator: " ").map(String.init).filter { $0.count > 1 })
    }

    /// Escolhe o resultado mais parecido com a busca: nome igual > mais palavras em comum > menos palavras sobrando.
    public static func best(_ items: [Item], query: String) -> Item? {
        let q = tokens(query)
        guard !q.isEmpty else { return items.first }
        func score(_ i: Item) -> Double {
            if i.name.lowercased() == query.lowercased() { return 1_000 }
            let n = tokens(i.name)
            let common = Double(q.intersection(n).count)
            let extra = Double(n.subtracting(q).count)
            return common * 10 - extra
        }
        return items.enumerated().max { a, b in
            let sa = score(a.element), sb = score(b.element)
            return sa == sb ? a.offset > b.offset : sa < sb
        }?.element
    }
}
