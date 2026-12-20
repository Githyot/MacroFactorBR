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
}
