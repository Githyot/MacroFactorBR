import Foundation

// Planilha .xlsx sem dependências: XML do Office Open + um ZIP sem compressão.
// Abre no Numbers, Excel, Google Planilhas e LibreOffice.

public enum SheetCell: Equatable, Sendable {
    case text(String)
    case number(Double)
    /// Dia no formato AAAA-MM-DD, gravado como data de verdade (dá para filtrar e fazer gráfico).
    case day(String)
    case empty
}

public struct Sheet: Equatable, Sendable {
    public var name: String
    public var header: [String]
    public var rows: [[SheetCell]]

    public init(name: String, header: [String], rows: [[SheetCell]]) {
        self.name = name
        self.header = header
        self.rows = rows
    }
}

public enum XLSXWriter {
    public static func data(_ sheets: [Sheet]) -> Data {
        var zip = ZipWriter()
        zip.add("[Content_Types].xml", contentTypes(sheets.count))
        zip.add("_rels/.rels", """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """)
        zip.add("xl/workbook.xml", workbook(sheets))
        zip.add("xl/_rels/workbook.xml.rels", workbookRels(sheets.count))
        zip.add("xl/styles.xml", styles)
        for (i, s) in sheets.enumerated() { zip.add("xl/worksheets/sheet\(i + 1).xml", worksheet(s)) }
        return zip.finish()
    }

    private static func contentTypes(_ n: Int) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        """
        for i in 1...max(n, 1) {
            s += "<Override PartName=\"/xl/worksheets/sheet\(i).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        return s + "</Types>"
    }

    private static func workbook(_ sheets: [Sheet]) -> String {
        var used = Set<String>()
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>
        """
        for (i, sheet) in sheets.enumerated() {
            // Nome de aba: até 31 caracteres, sem : \ / ? * [ ], único.
            var name = String(sheet.name.filter { !":\\/?*[]".contains($0) }.prefix(31))
            if name.isEmpty || used.contains(name) { name = "Planilha \(i + 1)" }
            used.insert(name)
            s += "<sheet name=\"\(escape(name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
        }
        return s + "</sheets></workbook>"
    }

    private static func workbookRels(_ n: Int) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        """
        for i in 1...max(n, 1) {
            s += "<Relationship Id=\"rId\(i)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(i).xml\"/>"
        }
        s += "<Relationship Id=\"rId\(n + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        return s + "</Relationships>"
    }

    /// Estilo 0 = normal, 1 = data (dd/mm/aaaa), 2 = cabeçalho em negrito.
    private static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="1"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/></numFmts><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>
    """

    static func column(_ i: Int) -> String {
        var n = i + 1
        var s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(UnicodeScalar(65 + r)!) + s
            n = (n - 1) / 26
        }
        return s
    }

    private static func number(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int(v)) }
        return String(format: "%.4f", v).replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
    }

    private static func worksheet(_ sheet: Sheet) -> String {
        var s = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols><col min="1" max="1" width="12" customWidth="1"/></cols><sheetData>
        """
        s += "<row r=\"1\">"
        for (c, h) in sheet.header.enumerated() {
            s += "<c r=\"\(column(c))1\" s=\"2\" t=\"inlineStr\"><is><t>\(escape(h))</t></is></c>"
        }
        s += "</row>"
        for (r, row) in sheet.rows.enumerated() {
            let ref = r + 2
            s += "<row r=\"\(ref)\">"
            for (c, cell) in row.enumerated() {
                let a = "\(column(c))\(ref)"
                switch cell {
                case let .text(t): s += "<c r=\"\(a)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escape(t))</t></is></c>"
                case let .number(v) where v.isFinite: s += "<c r=\"\(a)\"><v>\(number(v))</v></c>"
                case let .day(d): s += "<c r=\"\(a)\" s=\"1\"><v>\(CivilDay.number(d) + 25569)</v></c>"
                default: break
                }
            }
            s += "</row>"
        }
        return s + "</sheetData></worksheet>"
    }

    static func escape(_ s: String) -> String {
        var out = ""
        for ch in s.unicodeScalars {
            switch ch {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\t", "\n", "\r": out.unicodeScalars.append(ch)
            default:
                // Caracteres de controle não valem em XML.
                if ch.value >= 0x20 { out.unicodeScalars.append(ch) }
            }
        }
        return out
    }
}

/// ZIP mínimo (método "stored"), suficiente para .xlsx.
struct ZipWriter {
    private var body = Data()
    private var central = Data()
    private var count: UInt16 = 0

    private static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in data { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }

    private static func le16(_ v: UInt16, _ d: inout Data) { d.append(UInt8(v & 0xFF)); d.append(UInt8(v >> 8)) }
    private static func le32(_ v: UInt32, _ d: inout Data) { for i in 0..<4 { d.append(UInt8((v >> (8 * UInt32(i))) & 0xFF)) } }

    mutating func add(_ path: String, _ text: String) {
        let content = Data(text.utf8)
        let name = Data(path.utf8)
        let crc = Self.crc32(content)
        let offset = UInt32(body.count)
        // 1980-01-01 00:00 no formato do DOS.
        let time: UInt16 = 0, date: UInt16 = 0x21

        var local = Data()
        Self.le32(0x0403_4B50, &local)
        Self.le16(20, &local); Self.le16(0x0800, &local); Self.le16(0, &local)
        Self.le16(time, &local); Self.le16(date, &local)
        Self.le32(crc, &local); Self.le32(UInt32(content.count), &local); Self.le32(UInt32(content.count), &local)
        Self.le16(UInt16(name.count), &local); Self.le16(0, &local)
        body.append(local); body.append(name); body.append(content)

        var c = Data()
        Self.le32(0x0201_4B50, &c)
        Self.le16(20, &c); Self.le16(20, &c); Self.le16(0x0800, &c); Self.le16(0, &c)
        Self.le16(time, &c); Self.le16(date, &c)
        Self.le32(crc, &c); Self.le32(UInt32(content.count), &c); Self.le32(UInt32(content.count), &c)
        Self.le16(UInt16(name.count), &c); Self.le16(0, &c); Self.le16(0, &c); Self.le16(0, &c); Self.le16(0, &c)
        Self.le32(0, &c); Self.le32(offset, &c)
        central.append(c); central.append(name)
        count += 1
    }

    func finish() -> Data {
        var out = body
        out.append(central)
        var end = Data()
        Self.le32(0x0605_4B50, &end)
        Self.le16(0, &end); Self.le16(0, &end); Self.le16(count, &end); Self.le16(count, &end)
        Self.le32(UInt32(central.count), &end); Self.le32(UInt32(body.count), &end); Self.le16(0, &end)
        out.append(end)
        return out
    }
}

// MARK: - Exportação no formato do MacroFactor

public enum DataExport {
    public struct Input: Sendable {
        public var dailyNutrients: [String: Nutrients]
        public var weights: [WeightEntry]
        public var bodyFat: [BodyFatReading]
        public var measurements: [BodyMeasurement]
        public var expenditure: [ExpenditurePoint]
        public var steps: [String: Int]
        public var checkIns: [CheckIn]

        public init(dailyNutrients: [String: Nutrients], weights: [WeightEntry], bodyFat: [BodyFatReading],
                    measurements: [BodyMeasurement], expenditure: [ExpenditurePoint], steps: [String: Int], checkIns: [CheckIn]) {
            self.dailyNutrients = dailyNutrients
            self.weights = weights
            self.bodyFat = bodyFat
            self.measurements = measurements
            self.expenditure = expenditure
            self.steps = steps
            self.checkIns = checkIns
        }
    }

    private static func n(_ v: Double?, digits: Int = 1) -> SheetCell {
        guard let v, v.isFinite else { return .empty }
        let f = pow(10, Double(digits))
        return .number((v * f).rounded() / f)
    }

    /// Mesmas abas da exportação do MacroFactor, mais os check-ins.
    public static func sheets(_ input: Input) -> [Sheet] {
        let days = input.dailyNutrients.keys.sorted()
        let macros = Sheet(
            name: "Calorias e macros",
            header: ["Data", "Calorias (kcal)", "Gordura (g)", "Carboidratos (g)", "Proteína (g)"],
            rows: days.map { d in
                let x = input.dailyNutrients[d]!
                return [.day(d), n(x[.kcal], digits: 0), n(x[.fat], digits: 0), n(x[.carbs], digits: 0), n(x[.protein], digits: 0)]
            }
        )
        let microKeys = NutrientKey.allCases.filter { ![.kcal, .protein, .carbs, .fat].contains($0) }
        let micros = Sheet(
            name: "Micronutrientes",
            header: ["Data"] + microKeys.map { "\($0.label) (\($0.unit))" },
            rows: days.map { d in [.day(d)] + microKeys.map { n(input.dailyNutrients[d]?[$0]) } }
        )
        let bfByDay = Dictionary(input.bodyFat.map { ($0.date, $0.pct) }, uniquingKeysWith: { _, b in b })
        let weighDays = Set(input.weights.map(\.date)).union(bfByDay.keys).sorted()
        let weightByDay = Dictionary(input.weights.map { ($0.date, $0.kg) }, uniquingKeysWith: { _, b in b })
        let scale = Sheet(
            name: "Peso na balança",
            header: ["Data", "Peso (kg)", "Gordura (%)"],
            rows: weighDays.map { [.day($0), n(weightByDay[$0], digits: 2), n(bfByDay[$0])] }
        )
        let sites = BodyMeasurement.Site.allCases
        let body = Sheet(
            name: "Medidas",
            header: ["Data"] + sites.map { "\($0.label) (cm)" },
            rows: input.measurements.sorted { $0.date < $1.date }.map { m in [.day(m.date)] + sites.map { n(m.cm[$0]) } }
        )
        var trendRows: [[SheetCell]] = []
        if let first = input.weights.map(\.date).min(),
           let last = ([input.expenditure.last?.date].compactMap { $0 } + input.weights.map(\.date)).max() {
            let start = CivilDay.number(first), end = max(CivilDay.number(last), start)
            let trend = Expenditure.dailyTrend(input.weights, from: start, to: end)
            trendRows = (start...end).compactMap { d in trend[d].map { [.day(CivilDay.key(d)), n($0, digits: 2)] } }
        }
        let trend = Sheet(name: "Peso de tendência", header: ["Data", "Peso de tendência (kg)"], rows: trendRows)
        let expenditure = Sheet(name: "Gasto", header: ["Data", "Gasto (kcal)"],
                                rows: input.expenditure.map { [.day($0.date), .number(Double($0.kcal))] })
        let steps = Sheet(name: "Passos", header: ["Data", "Passos"],
                          rows: input.steps.keys.sorted().map { [.day($0), .number(Double(input.steps[$0]!))] })
        let checkIns = Sheet(
            name: "Check-ins",
            header: ["Data", "Peso de tendência (kg)", "Gordura (%)", "Massa magra (kg)", "Gasto (kcal)", "Ritmo (% do peso/semana)",
                     "Calorias (kcal)", "Proteína (g)", "Gordura (g)", "Carboidratos (g)"],
            rows: input.checkIns.sorted { $0.date < $1.date }.map { c in
                [.day(c.date), n(c.trendWeightKg, digits: 2), n(c.bodyFatPct), n(c.leanMassKg), .number(Double(c.tdee)),
                 n(c.weeklyRatePct, digits: 2), .number(Double(c.kcal)), .number(Double(c.protein)), .number(Double(c.fat)),
                 .number(Double(c.carbs))]
            }
        )
        return [macros, micros, scale, body, trend, expenditure, steps, checkIns]
    }
}
