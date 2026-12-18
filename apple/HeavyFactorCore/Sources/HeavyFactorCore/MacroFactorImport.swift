import Foundation

/// Importa a planilha exportada pelo MacroFactor (More › Data Management › Export) e também a
/// exportada pelo próprio HeavyFactor. As abas são reconhecidas pelos cabeçalhos, em inglês ou português.
public enum MacroFactorImport {
    public struct Result: Sendable {
        /// Totais por dia (calorias, macros e micros). Não viram itens do diário: só alimentam o gasto e o histórico.
        public var daily: [String: Nutrients] = [:]
        public var weights: [WeightEntry] = []
        public var bodyFat: [BodyFatReading] = []
        public var measurements: [BodyMeasurement] = []
        /// Gasto diário calculado pelo MacroFactor.
        public var expenditure: [String: Int] = [:]
        public var steps: [String: Int] = [:]

        public init() {}

        public var isEmpty: Bool {
            daily.isEmpty && weights.isEmpty && bodyFat.isEmpty && measurements.isEmpty && expenditure.isEmpty
        }
    }

    static func normalize(_ s: String) -> String {
        s.withoutAccents.replacingPattern("\\s+", with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Dia AAAA-MM-DD a partir do número de série do Excel ou de um texto de data.
    static func day(_ v: XLSXReader.Value?) -> String? {
        switch v {
        case let .number(n)? where n > 20_000 && n < 80_000:
            return CivilDay.key(Int(n.rounded(.down)) - 25569)
        case let .text(t)?:
            if let m = t.firstMatch("(\\d{4})-(\\d{2})-(\\d{2})"), let y = m.groups[0], let mo = m.groups[1], let d = m.groups[2] {
                return "\(y)-\(mo)-\(d)"
            }
            if let m = t.firstMatch("(\\d{1,2})/(\\d{1,2})/(\\d{4})"), let d = m.groups[0].flatMap({ Int($0) }),
               let mo = m.groups[1].flatMap({ Int($0) }), let y = m.groups[2] {
                return String(format: "%@-%02d-%02d", y, mo, d)
            }
            return nil
        default:
            return nil
        }
    }

    private static let microHeaders: [String: NutrientKey] = {
        var map: [String: NutrientKey] = [
            "sugars (g)": .sugars, "sugars added (g)": .addedSugars, "added sugars (g)": .addedSugars,
            "saturated fat (g)": .saturatedFat, "trans fat (g)": .transFat, "fiber (g)": .fiber,
            "sodium (mg)": .sodium, "calcium (mg)": .calcium, "iron (mg)": .iron, "potassium (mg)": .potassium,
            "magnesium (mg)": .magnesium, "zinc (mg)": .zinc, "vitamin a (mcg)": .vitaminA, "vitamin c (mg)": .vitaminC,
            "vitamin d (mcg)": .vitaminD, "b12, cobalamin (mcg)": .vitaminB12, "cholesterol (mg)": .cholesterol,
            "leucine (g)": .leucine,
            "calories (kcal)": .kcal, "energy (kcal)": .kcal, "protein (g)": .protein, "fat (g)": .fat, "carbs (g)": .carbs,
            "carbohydrates (g)": .carbs,
            // Exportação do HeavyFactor
            "calorias (kcal)": .kcal, "proteina (g)": .protein, "gordura (g)": .fat, "carboidratos (g)": .carbs,
        ]
        for k in NutrientKey.allCases {
            map[normalize("\(k.label) (\(k.unit))")] = k
            map[normalize("\(k.label) (\(k.unit == "µg" ? "mcg" : k.unit))")] = k
        }
        return map
    }()

    private static let siteHeaders: [String: BodyMeasurement.Site] = {
        var map: [String: BodyMeasurement.Site] = [
            "neck": .neck, "shoulders": .shoulders, "chest": .chest, "waist": .waist, "hips": .hips,
            "left bicep": .leftBicep, "right bicep": .rightBicep, "left forearm": .leftForearm, "right forearm": .rightForearm,
            "left thigh": .leftThigh, "right thigh": .rightThigh, "left calf": .leftCalf, "right calf": .rightCalf,
        ]
        for s in BodyMeasurement.Site.allCases { map[normalize(s.label)] = s }
        return map
    }()

    public static func parse(_ data: Data) throws -> Result {
        try parse(tables: XLSXReader.read(data))
    }

    public static func parse(tables: [XLSXReader.Table]) throws -> Result {
        var r = Result()
        var fat: [String: Double] = [:]
        for t in tables {
            guard let headerRow = t.rows.first else { continue }
            let header = headerRow.mapValues { normalize($0.text) }
            guard let dateCol = header.first(where: { $0.value == "date" || $0.value == "data" })?.key else { continue }
            let body = t.rows.dropFirst()
            func each(_ f: (String, [Int: XLSXReader.Value]) -> Void) {
                for row in body { if let d = day(row[dateCol]) { f(d, row) } }
            }
            let cols = header.filter { $0.key != dateCol }
            let names = Set(cols.values)

            // Peso na balança (+ % de gordura)
            if let wCol = cols.first(where: { $0.value.hasPrefix("weight (") || $0.value == "peso (kg)" })?.key {
                let lbs = header[wCol]?.contains("lb") == true
                let fCol = cols.first(where: { $0.value.hasPrefix("fat percent") || $0.value == "gordura (%)" || $0.value == "body fat (%)" })?.key
                each { d, row in
                    if let kg = row[wCol]?.number, kg > 0 {
                        let v = lbs ? kg * 0.45359237 : kg
                        if (20...400).contains(v) { r.weights.append(WeightEntry(date: d, kg: (v * 100).rounded() / 100, source: .app)) }
                    }
                    if let fCol, let pct = row[fCol]?.number, (3...60).contains(pct) { fat[d] = pct }
                }
                continue
            }
            // Gasto
            if let eCol = cols.first(where: { $0.value == "expenditure" || $0.value.hasPrefix("expenditure (") || $0.value == "gasto (kcal)" })?.key {
                each { d, row in if let v = row[eCol]?.number, v > 500 { r.expenditure[d] = Int(v.rounded()) } }
                continue
            }
            // Passos
            if let sCol = cols.first(where: { $0.value == "steps" || $0.value == "passos" })?.key {
                each { d, row in if let v = row[sCol]?.number, v > 0 { r.steps[d] = Int(v) } }
                continue
            }
            // Peso de tendência e check-ins: o app recalcula.
            if names.contains(where: { $0.hasPrefix("trend weight") || $0.hasPrefix("peso de tendencia") }) { continue }
            // Medidas corporais
            let siteCols: [(Int, BodyMeasurement.Site, Bool)] = cols.compactMap { col, name in
                guard let m = name.firstMatch("^(.+?) \\((cm|in)\\)$"), let base = m.groups[0], let site = siteHeaders[base] else { return nil }
                return (col, site, m.groups[1] == "in")
            }
            let visualCol = cols.first(where: { $0.value.contains("visual body fat") })?.key
            if !siteCols.isEmpty || visualCol != nil {
                each { d, row in
                    var cm: [BodyMeasurement.Site: Double] = [:]
                    for (col, site, inches) in siteCols {
                        if let v = row[col]?.number, v > 0 { cm[site] = ((inches ? v * 2.54 : v) * 10).rounded() / 10 }
                    }
                    if !cm.isEmpty { r.measurements.append(BodyMeasurement(date: d, cm: cm)) }
                    // Avaliação visual só vale se a balança não mediu nesse dia.
                    if let visualCol, let pct = row[visualCol]?.number, (3...60).contains(pct), fat[d] == nil { fat[d] = pct }
                }
                continue
            }
            // Calorias, macros e micronutrientes
            let nutrientCols = cols.compactMap { col, name in microHeaders[name].map { (col, $0) } }
            if !nutrientCols.isEmpty {
                each { d, row in
                    var n = r.daily[d] ?? [:]
                    for (col, key) in nutrientCols { if let v = row[col]?.number { n[key] = v } }
                    if !n.isEmpty { r.daily[d] = n }
                }
            }
        }
        r.bodyFat = fat.map { BodyFatReading(date: $0.key, pct: $0.value) }.sorted { $0.date < $1.date }
        r.weights.sort { $0.date < $1.date }
        r.measurements.sort { $0.date < $1.date }
        // Dias só com micros (sem calorias) não contam como dia registrado.
        r.daily = r.daily.filter { $0.value[.kcal] != nil || $0.value[.protein] != nil }
        return r
    }
}
