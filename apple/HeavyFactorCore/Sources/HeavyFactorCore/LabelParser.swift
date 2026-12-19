import Foundation

/// Lê o texto (OCR) de uma tabela nutricional brasileira e converte para valores por 100 g.
/// Formato novo (RDC 429/2020 e IN 75/2020: colunas 100 g | porção | %VD) e antigo (RDC 360/2003: porção | %VD).
public struct ParsedLabel: Equatable, Sendable {
    public enum Format: Sendable { case per100, perServing, unknown }
    public struct Serving: Equatable, Sendable {
        public var amount: Double
        public var unit: String
        public var description: String?
    }

    public var per100g: Nutrients
    public var serving: Serving?
    public var format: Format
    public var found: [NutrientKey]
    public var warnings: [String]
}

public enum LabelParser {
    // A ordem importa: rótulos mais específicos antes dos genéricos.
    static let linePatterns: [(NutrientKey, String)] = [
        (.kcal, "valor\\s*energ|energia\\b|calorias"),
        (.addedSugars, "acucares?\\s*adicionad"),
        (.sugars, "acucares?(\\s*totais)?"),
        (.carbs, "carboidratos?"),
        (.protein, "proteinas?"),
        (.saturatedFat, "gorduras?\\s*saturad"),
        (.transFat, "gorduras?\\s*trans"),
        (.fat, "gorduras?\\s*(totais|total)|lipidios|^gorduras?\\b"),
        (.fiber, "fibras?\\s*(alimentar|alimentares)?"),
        (.sodium, "sodio"),
        (.calcium, "calcio"),
        (.iron, "ferro\\b"),
        (.potassium, "potassio"),
        (.magnesium, "magnesio"),
        (.zinc, "zinco"),
        (.vitaminA, "vitamina\\s*a\\b"),
        (.vitaminC, "vitamina\\s*c\\b"),
        (.vitaminD, "vitamina\\s*d\\b"),
        (.vitaminB12, "vitamina\\s*b\\s*12"),
        (.cholesterol, "colesterol"),
    ]

    /// Linhas que citam um nutriente mas não trazem o valor dele.
    static let ignoreLine = "nao contem quantidade|percentual de valores|valores diarios|%\\s*vd\\s*\\*|dieta de"

    public static func normalize(_ text: String) -> String {
        text.withoutAccents
            .replacingOccurrences(of: "|", with: " ")
            .replacingPattern("µg|mcg", with: "ug")
            // OCR troca 0 por "o" perto de dígitos: "1oo", "6,o", "o,5"
            .replacingPattern("\\b(?:\\d[\\do]*(?:[.,][\\do]+)?|o[.,]\\d+)(?=\\s|$|g\\b|mg\\b|%)") {
                $0.replacingOccurrences(of: "o", with: "0")
            }
            .replacingPattern("[ \\t]+", with: " ")
    }

    static func parseServing(_ text: String) -> ParsedLabel.Serving? {
        guard let m = text.firstMatch("porcao(?:\\s*de)?\\s*:?\\s*(\\d+(?:[.,]\\d+)?)\\s*(g|ml)\\b\\s*(\\([^)]*\\))?"),
              let amountText = m.groups[0], let amount = parseDecimal(amountText), let unit = m.groups[1] else { return nil }
        let desc = m.groups[2]?.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
            .trimmingCharacters(in: .whitespaces)
        return .init(amount: amount, unit: unit, description: desc?.isEmpty == false ? desc : nil)
    }

    /// Números de valor da linha, sem kJ, %VD e números do próprio rótulo (ex.: "B12").
    public static func valuesInLine(_ rest: String) -> [Double] {
        let cleaned = rest
            .replacingPattern("\\(\\s*(k?cal|kj|g|mg|ug)\\s*\\)", with: " ")
            .replacingPattern("\\d+(?:[.,]\\d+)?\\s*kj\\b", with: " ")
            .replacingPattern("\\d+(?:[.,]\\d+)?\\s*%", with: " ")
            .replacingPattern("[=*]", with: " ")
        return cleaned.allMatches("\\d+(?:[.,]\\d+)?").compactMap(parseDecimal)
    }

    public static func parse(_ rawText: String) -> ParsedLabel {
        let text = normalize(rawText)
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let serving = parseServing(text)
        var warnings: [String] = []

        let hasPer100Column = lines.contains { $0.has("\\b100\\s*(g|ml)\\b") && !$0.has("porcao") && !$0.has("kcal|kj") }
        let format: ParsedLabel.Format = hasPer100Column ? .per100 : serving != nil ? .perServing : .unknown

        var raw: Nutrients = [:]
        var found: [NutrientKey] = []
        for line in lines where !line.has(ignoreLine) {
            for (key, pattern) in linePatterns {
                guard let m = line.firstMatch(pattern) else { continue }
                if raw[key] != nil { break } // primeira ocorrência vale
                if key == .kcal, line.has("\\bkj\\b"), !line.has("kcal") { break } // linha só em kJ
                if let v = valuesInLine(String(line[m.range.upperBound...])).first {
                    raw[key] = v
                    found.append(key)
                }
                break
            }
        }

        var per100g = raw
        if format == .perServing, let serving, serving.amount > 0 {
            let factor = 100 / serving.amount
            per100g = raw.mapValues { ($0 * factor * 100).rounded() / 100 }
        } else if format == .unknown, !raw.isEmpty {
            warnings.append("Não encontrei a porção nem a coluna de 100 g. Confira se os valores são por 100 g.")
        }

        if per100g[.kcal] == nil, per100g[.protein] != nil || per100g[.carbs] != nil || per100g[.fat] != nil {
            per100g[.kcal] = per100g.atwaterKcal.rounded()
            warnings.append("Valor energético não lido; estimei pelas gramas de proteína, carboidrato e gordura.")
        }

        let macroSum = (per100g[.protein] ?? 0) + (per100g[.carbs] ?? 0) + (per100g[.fat] ?? 0)
        if macroSum > 105 {
            warnings.append("A soma dos macronutrientes passa de 100 g por 100 g. Revise os números.")
        }
        if let kcal = per100g[.kcal], macroSum > 0, abs(per100g.atwaterKcal - kcal) > max(40, kcal * 0.25) {
            warnings.append("As calorias não batem com os macronutrientes. Revise os números.")
        }
        for key in [NutrientKey.kcal, .protein, .carbs, .fat] where !found.contains(key) {
            warnings.append("Não consegui ler: \(key.label.lowercased()).")
        }
        return ParsedLabel(per100g: per100g, serving: serving, format: format, found: found, warnings: warnings)
    }

    // MARK: Reconstrução de linhas a partir das caixas do OCR

    /// Palavra lida pelo OCR com a caixa em coordenadas da foto (origem no topo).
    public struct OcrWord: Sendable {
        public var text: String
        public var left: Double
        public var top: Double
        public var width: Double
        public var height: Double
        public init(text: String, left: Double, top: Double, width: Double, height: Double) {
            self.text = text
            self.left = left
            self.top = top
            self.width = width
            self.height = height
        }
    }

    /// O OCR devolve o nome do nutriente e os números em blocos separados (colunas):
    /// agrupamos pela altura na foto para refazer cada linha da tabela.
    public static func lines(from words: [OcrWord]) -> String {
        guard !words.isEmpty else { return "" }
        let heights = words.map(\.height).sorted()
        let median = max(heights[heights.count / 2], 0.000_001)
        var rows: [(center: Double, words: [OcrWord])] = []
        for w in words.sorted(by: { $0.top + $0.height / 2 < $1.top + $1.height / 2 }) {
            let c = w.top + w.height / 2
            if let i = rows.firstIndex(where: { abs($0.center - c) < median * 0.6 }) {
                rows[i].words.append(w)
                rows[i].center = rows[i].words.reduce(0) { $0 + $1.top + $1.height / 2 } / Double(rows[i].words.count)
            } else {
                rows.append((c, [w]))
            }
        }
        return rows.sorted { $0.center < $1.center }
            .map { $0.words.sorted { $0.left < $1.left }.map(\.text).joined(separator: " ") }
            .joined(separator: "\n")
    }
}
