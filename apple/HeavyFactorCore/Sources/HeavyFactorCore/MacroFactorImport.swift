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

    // MARK: - Registro de alimentos (CSV da exportação granular)

    public struct FoodLog: Sendable {
        public var foods: [Food] = []
        public var entries: [DiaryEntry] = []
        public var days: Set<String> { Set(entries.map(\.date)) }
        public init() {}
    }

    /// CSV do registro de alimentos: uma linha por alimento, com data, hora, porção e nutrientes.
    public static func isFoodLogCSV(_ text: String) -> Bool {
        let head = String(text.prefix(600))
        return head.contains("Food Name") && head.contains("Serving")
    }

    /// Refeição pela hora do registro (o MacroFactor não exporta a refeição, só a hora).
    public static func meal(forTime time: String) -> Meal {
        let p = time.split(separator: ":").compactMap { Int($0) }
        let minutes = (p.first ?? 12) * 60 + (p.count > 1 ? p[1] : 0)
        switch minutes {
        case ..<630: return .breakfast
        case ..<900: return .lunch
        case ..<1110: return .snack
        case ..<1290: return .dinner
        default: return .supper
        }
    }

    /// Identificador estável (FNV-1a): reimportar o mesmo arquivo não duplica alimentos nem entradas.
    static func stableId(_ s: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        return String(h, radix: 16)
    }

    public static func foodLog(from text: String) -> FoodLog {
        let rows = HevyImport.parseCSV(text)
        guard let first = rows.first else { return FoodLog() }
        var keys: [String: NutrientKey] = [:]
        for h in first.keys { if let k = microHeaders[normalize(h)] { keys[h] = k } }
        func num(_ v: String?) -> Double? { v.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } }

        var log = FoodLog()
        var foods: [String: Food] = [:]
        var perDay: [String: Int] = [:]
        var variantsByName: [String: [(id: String, kcal100: Double)]] = [:]
        var bestGrams: [String: Double] = [:]
        for r in rows {
            guard let date = day(r["Date"].map { .text($0) }), let name = r["Food Name"]?.trimmingCharacters(in: .whitespaces),
                  !name.isEmpty else { continue }
            var totals: Nutrients = [:]
            for (h, k) in keys { if let v = num(r[h]) { totals[k] = v } }
            guard totals[.kcal] != nil || totals[.protein] != nil else { continue }
            let qty = num(r["Serving Qty"]) ?? 1
            let unitWeight = num(r["Serving Weight (g)"])
            let size = (r["Serving Size"] ?? "").trimmingCharacters(in: .whitespaces)
            let grams = unitWeight.map { $0 * qty } ?? 100
            guard grams > 0 else { continue }
            let per100 = totals.mapValues { ($0 / grams * 100 * 1000).rounded() / 1000 }
            // O MacroFactor arredonda as kcal de cada linha, então o mesmo alimento aparece com
            // valores por 100 g levemente diferentes. Variações de até 3% viram um só alimento,
            // guardando os valores da maior porção (a mais precisa).
            let kcal100 = per100[.kcal] ?? 0
            let base = normalize(name)
            let variants = variantsByName[base, default: []]
            let id: String
            if let v = variants.first(where: { abs($0.kcal100 - kcal100) <= max(3, $0.kcal100 * 0.03) }) {
                id = v.id
            } else {
                id = "mf-" + stableId(variants.isEmpty ? base : base + "|" + String(Int((kcal100 * 10).rounded())))
                variantsByName[base, default: []].append((id, kcal100))
            }
            let isGramsUnit = size.lowercased() == "g" || size.lowercased() == "ml"
            if foods[id] == nil || grams > bestGrams[id, default: 0] {
                bestGrams[id] = grams
                foods[id] = Food(id: id, name: name, source: .manual, category: "MacroFactor", per100g: per100,
                                 servingGrams: isGramsUnit ? nil : unitWeight,
                                 servingDescription: isGramsUnit || size.isEmpty ? nil : size)
            }
            let n = perDay[date, default: 0]
            perDay[date] = n + 1
            let note = isGramsUnit || size.isEmpty ? nil : "\(formatNumber(qty, digits: 2)) \(size) (\(formatNumber(grams)) g)"
            log.entries.append(DiaryEntry(id: "mf-\(date)-\(n)", date: date, meal: meal(forTime: r["Time"] ?? ""),
                                          foodId: id, grams: (grams * 10).rounded() / 10, note: note))
        }
        log.foods = foods.values.sorted { $0.name < $1.name }
        return log
    }

}
