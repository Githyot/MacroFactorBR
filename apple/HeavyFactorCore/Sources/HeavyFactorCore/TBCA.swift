import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Tabela Brasileira de Composição de Alimentos (TBCA, FoRC/USP), www.tbca.net.br.
///
/// Os dados não vão no repositório: o app baixa as páginas do site no próprio aparelho e guarda só
/// um cache local. Fonte sempre citada: "TBCA — Universidade de São Paulo (USP), Food Research Center (FoRC)".
public enum TBCA {
    public static let credit = "TBCA — Tabela Brasileira de Composição de Alimentos. Universidade de São Paulo (USP), Food Research Center (FoRC). www.tbca.net.br"
    public static let base = URL(string: "https://www.tbca.net.br/base-dados/")!

    public struct Item: Codable, Hashable, Sendable {
        public var code: String
        public var name: String
        public var group: String?
        public var brand: String?
        /// Endereço da página do alimento, relativo a /base-dados/.
        public var path: String
    }

    public static func listURL(page: Int) -> URL {
        URL(string: "composicao_alimentos.php?pagina=\(page)", relativeTo: base)!.absoluteURL
    }

    public static func detailURL(_ item: Item) -> URL? { URL(string: item.path, relativeTo: base)?.absoluteURL }

    // MARK: - HTML

    static func text(_ html: Substring) -> String {
        var s = String(html).replacingPattern("<[^>]+>", with: "")
        for (e, c) in [("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"),
                       ("&aacute;", "á"), ("&eacute;", "é"), ("&iacute;", "í"), ("&oacute;", "ó"), ("&uacute;", "ú"),
                       ("&atilde;", "ã"), ("&otilde;", "õ"), ("&ccedil;", "ç"), ("&acirc;", "â"), ("&ecirc;", "ê"),
                       ("&ocirc;", "ô"), ("&agrave;", "à"), ("&Aacute;", "Á"), ("&Eacute;", "É"), ("&Oacute;", "Ó")] {
            s = s.replacingOccurrences(of: e, with: c)
        }
        return s.replacingPattern("\\s+", with: " ").trimmingCharacters(in: .whitespaces)
    }

    static func cells(_ row: Substring, tag: String = "td") -> [Substring] {
        var out: [Substring] = []
        var rest = row[...]
        while let open = rest.range(of: "<\(tag)"), let gt = rest[open.upperBound...].firstIndex(of: ">"),
              let close = rest[gt...].range(of: "</\(tag)>") {
            out.append(rest[rest.index(after: gt)..<close.lowerBound])
            rest = rest[close.upperBound...]
        }
        return out
    }

    static func rows(_ html: Substring) -> [Substring] {
        var out: [Substring] = []
        var rest = html
        while let open = rest.range(of: "<tr"), let close = rest[open.upperBound...].range(of: "</tr>") {
            out.append(rest[open.lowerBound..<close.upperBound])
            rest = rest[close.upperBound...]
        }
        return out
    }

    /// Uma página da lista (100 alimentos): código, nome, grupo, marca e o link do detalhe.
    public static func parseList(_ html: String) -> [Item] {
        guard let start = html.range(of: "<tbody") else { return [] }
        let body = html[start.lowerBound...]
        return rows(body).compactMap { row in
            let c = cells(row)
            guard c.count >= 4, let href = c[0].range(of: "href='") ?? c[0].range(of: "href=\"") else { return nil }
            let tail = c[0][href.upperBound...]
            guard let end = tail.firstIndex(where: { $0 == "'" || $0 == "\"" }) else { return nil }
            let path = String(tail[..<end]).replacingOccurrences(of: "&amp;", with: "&")
            let code = text(c[0]), name = text(c[1])
            guard !code.isEmpty, !name.isEmpty, path.contains("int_composicao") else { return nil }
            let group = text(c[3]), brand = c.count > 4 ? text(c[4]) : ""
            return Item(code: code, name: name, group: group.isEmpty ? nil : group,
                        brand: brand.isEmpty ? nil : brand, path: path)
        }
    }

    public struct Detail: Codable, Hashable, Sendable {
        public var per100g: Nutrients
        public var portions: [FoodPortion]
    }

    /// Componente da TBCA → nutriente do app (a unidade do site já é a do app: g, mg ou µg).
    static let components: [(String, String, NutrientKey)] = [
        ("Energia", "kcal", .kcal),
        ("Carboidrato total", "g", .carbs),
        ("Proteína", "g", .protein),
        ("Lipídios", "g", .fat),
        ("Fibra alimentar", "g", .fiber),
        ("Colesterol", "mg", .cholesterol),
        ("Ácidos graxos saturados", "g", .saturatedFat),
        ("Ácidos graxos trans", "g", .transFat),
        ("Cálcio", "mg", .calcium),
        ("Ferro", "mg", .iron),
        ("Sódio", "mg", .sodium),
        ("Magnésio", "mg", .magnesium),
        ("Potássio", "mg", .potassium),
        ("Zinco", "mg", .zinc),
        ("Vitamina A (RAE)", "mcg", .vitaminA),
        ("Vitamina D", "mcg", .vitaminD),
        ("Vitamina C", "mg", .vitaminC),
        ("Vitamina B12", "mcg", .vitaminB12),
        ("Açúcar de adição", "g", .addedSugars),
    ]

    /// "1,81" → 1.81; "tr" (traços) → 0; "NA", "-" ou vazio → nil.
    static func value(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).lowercased()
        if t == "tr" { return 0 }
        let plain = t.contains(",") ? t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") : t
        return Double(plain)
    }

    /// "Colher sopa cheia (45 g)" → porção de 45 g; "Copo americano duplo (200 mL)" → 200 g.
    static func portion(_ header: String) -> FoodPortion? {
        guard let m = header.range(of: "\\(([0-9][0-9.,]*) ?(g|mL|ml)\\)\\s*$", options: .regularExpression) else { return nil }
        let inside = header[m].dropFirst().dropLast()
        let num = inside.split(separator: " ").first.map(String.init) ?? ""
        guard let grams = value(num.replacingOccurrences(of: "g", with: "").replacingOccurrences(of: "mL", with: "")), grams > 0 else { return nil }
        var name = header[..<m.lowerBound].trimmingCharacters(in: .whitespaces)
        name = name.replacingOccurrences(of: "/ ", with: "/")
        let first = name.prefix(1).lowercased()
        return FoodPortion("\(first)\(name.dropFirst()) (\(formatNumber(grams)) \(inside.hasSuffix("L") || inside.hasSuffix("l") ? "ml" : "g"))", grams)
    }

    /// Página de um alimento: nutrientes por 100 g e as medidas caseiras das colunas.
    public static func parseDetail(_ html: String) -> Detail? {
        guard let t = html.range(of: "<table"), let end = html[t.lowerBound...].range(of: "</table>") else { return nil }
        let table = html[t.lowerBound..<end.upperBound]
        let all = rows(table)
        guard let head = all.first else { return nil }
        let headers = cells(head, tag: "th").map(text)
        guard headers.count >= 3, headers[2].lowercased().contains("100") else { return nil }
        var n: Nutrients = [:]
        for row in all.dropFirst() {
            let c = cells(row).map(text)
            guard c.count >= 3 else { continue }
            for (label, unit, key) in components where c[0] == label && c[1] == unit {
                if let v = value(c[2]) { n[key] = v }
            }
        }
        guard n[.kcal] != nil || n[.protein] != nil else { return nil }
        let portions = headers.dropFirst(3).compactMap(portion)
        return Detail(per100g: n, portions: portions)
    }

    public static func food(_ item: Item, _ d: Detail) -> Food {
        var f = Food(id: "tbca-\(item.code)", name: item.name, brand: item.brand, source: .tbca,
                     category: item.group, per100g: d.per100g, createdAt: nil)
        f.portions = d.portions.isEmpty ? nil : d.portions
        return f
    }

    // MARK: - Download

    public struct Progress: Sendable {
        public var done: Int
        public var total: Int
    }

    /// Baixa a lista (até acabar as páginas) e o detalhe de cada alimento que ainda não está em `have`.
    /// Devolve os alimentos novos aos poucos por `save`, para dar para continuar de onde parou.
    public static func download(have: Set<String>, session: URLSession = .shared, concurrency: Int = 4,
                                progress: @escaping @Sendable (Progress) async -> Void,
                                save: @escaping @Sendable ([Food]) async -> Void) async throws {
        var items: [Item] = []
        var page = 1
        while page < 200 {
            let html = try await get(listURL(page: page), session)
            let found = parseList(html)
            if found.isEmpty { break }
            items += found
            page += 1
            try Task.checkCancellation()
        }
        guard !items.isEmpty else { throw URLError(.cannotParseResponse) }
        var seen = Set<String>()
        let missing = items.filter { seen.insert($0.code).inserted && !have.contains("tbca-\($0.code)") }
        let total = seen.count
        var done = total - missing.count
        await progress(Progress(done: done, total: total))
        var batch: [Food] = []
        try await withThrowingTaskGroup(of: Food?.self) { group in
            var it = missing.makeIterator()
            func next() {
                guard let item = it.next() else { return }
                group.addTask {
                    guard let url = detailURL(item) else { return nil }
                    for attempt in 0..<3 {
                        do {
                            let html = try await get(url, session)
                            return parseDetail(html).map { food(item, $0) }
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000)
                        }
                    }
                    return nil
                }
            }
            for _ in 0..<concurrency { next() }
            while let r = try await group.next() {
                done += 1
                if let r { batch.append(r) }
                if batch.count >= 50 {
                    await save(batch)
                    batch = []
                }
                if done % 10 == 0 { await progress(Progress(done: done, total: total)) }
                next()
            }
        }
        if !batch.isEmpty { await save(batch) }
        await progress(Progress(done: total, total: total))
    }

    static func get(_ url: URL, _ session: URLSession) async throws -> String {
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.setValue("HeavyFactor (app pessoal; cita TBCA/USP como fonte)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await session.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return String(decoding: data, as: UTF8.self)
    }
}
