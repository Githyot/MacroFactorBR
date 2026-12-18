import Foundation

// Leitura de .xlsx sem dependências (roda no iPhone e no Linux dos testes):
// ZIP → DEFLATE (RFC 1951) → XML das abas. Só o necessário para ler planilhas exportadas por apps.

public enum XLSXReadError: Error, LocalizedError {
    case notZip, corrupt(String), notSpreadsheet

    public var errorDescription: String? {
        switch self {
        case .notZip: "O arquivo não é uma planilha .xlsx."
        case let .corrupt(what): "Planilha danificada (\(what))."
        case .notSpreadsheet: "O arquivo não tem abas de planilha."
        }
    }
}

// MARK: - DEFLATE

enum Inflate {
    private struct Huffman {
        var counts = [Int](repeating: 0, count: 16)
        var symbols: [Int] = []

        init(lengths: [Int]) {
            for l in lengths { counts[l] += 1 }
            counts[0] = 0
            var offs = [Int](repeating: 0, count: 16)
            for i in 1..<16 { offs[i] = offs[i - 1] + counts[i - 1] }
            symbols = [Int](repeating: 0, count: lengths.count)
            for (sym, l) in lengths.enumerated() where l != 0 {
                symbols[offs[l]] = sym
                offs[l] += 1
            }
        }
    }

    private struct Bits {
        let data: [UInt8]
        var pos = 0
        var bitBuf = 0
        var bitCount = 0

        mutating func bits(_ n: Int) throws -> Int {
            var v = bitBuf
            while bitCount < n {
                guard pos < data.count else { throw XLSXReadError.corrupt("fim inesperado") }
                v |= Int(data[pos]) << bitCount
                pos += 1
                bitCount += 8
            }
            bitBuf = v >> n
            bitCount -= n
            return v & ((1 << n) - 1)
        }

        mutating func decode(_ h: Huffman) throws -> Int {
            var code = 0, first = 0, index = 0
            for len in 1..<16 {
                code |= try bits(1)
                let count = h.counts[len]
                if code - count < first { return h.symbols[index + (code - first)] }
                index += count
                first += count
                first <<= 1
                code <<= 1
            }
            throw XLSXReadError.corrupt("código inválido")
        }
    }

    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
                                   4097, 6145, 8193, 12289, 16385, 24577]
    private static let distExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

    private static let fixed: (Huffman, Huffman) = {
        var l = [Int](repeating: 8, count: 288)
        for i in 144..<256 { l[i] = 9 }
        for i in 256..<280 { l[i] = 7 }
        return (Huffman(lengths: l), Huffman(lengths: [Int](repeating: 5, count: 30)))
    }()

    static func inflate(_ input: [UInt8], expectedSize: Int = 0) throws -> [UInt8] {
        var s = Bits(data: input)
        var out: [UInt8] = []
        out.reserveCapacity(expectedSize)
        var last = 0
        repeat {
            last = try s.bits(1)
            let type = try s.bits(2)
            switch type {
            case 0:
                s.bitBuf = 0
                s.bitCount = 0
                guard s.pos + 4 <= input.count else { throw XLSXReadError.corrupt("bloco") }
                let len = Int(input[s.pos]) | Int(input[s.pos + 1]) << 8
                s.pos += 4
                guard s.pos + len <= input.count else { throw XLSXReadError.corrupt("bloco") }
                out.append(contentsOf: input[s.pos..<s.pos + len])
                s.pos += len
            case 1:
                try codes(&s, &out, fixed.0, fixed.1)
            case 2:
                let nlen = try s.bits(5) + 257, ndist = try s.bits(5) + 1, ncode = try s.bits(4) + 4
                let order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]
                var lengths = [Int](repeating: 0, count: 19)
                for i in 0..<ncode { lengths[order[i]] = try s.bits(3) }
                let lencode = Huffman(lengths: lengths)
                var all: [Int] = []
                while all.count < nlen + ndist {
                    let sym = try s.decode(lencode)
                    if sym < 16 {
                        all.append(sym)
                    } else {
                        var value = 0, rep = 0
                        if sym == 16 {
                            guard let prev = all.last else { throw XLSXReadError.corrupt("repetição") }
                            value = prev
                            rep = 3 + (try s.bits(2))
                        } else if sym == 17 {
                            rep = 3 + (try s.bits(3))
                        } else {
                            rep = 11 + (try s.bits(7))
                        }
                        all.append(contentsOf: [Int](repeating: value, count: rep))
                    }
                }
                guard all.count == nlen + ndist else { throw XLSXReadError.corrupt("tabela") }
                try codes(&s, &out, Huffman(lengths: Array(all[0..<nlen])), Huffman(lengths: Array(all[nlen...])))
            default:
                throw XLSXReadError.corrupt("tipo de bloco")
            }
        } while last == 0
        return out
    }

    private static func codes(_ s: inout Bits, _ out: inout [UInt8], _ lencode: Huffman, _ distcode: Huffman) throws {
        while true {
            var sym = try s.decode(lencode)
            if sym < 256 {
                out.append(UInt8(sym))
            } else if sym == 256 {
                return
            } else {
                sym -= 257
                guard sym < 29 else { throw XLSXReadError.corrupt("comprimento") }
                let len = lengthBase[sym] + (try s.bits(lengthExtra[sym]))
                let dsym = try s.decode(distcode)
                guard dsym < 30 else { throw XLSXReadError.corrupt("distância") }
                let dist = distBase[dsym] + (try s.bits(distExtra[dsym]))
                guard dist <= out.count else { throw XLSXReadError.corrupt("distância") }
                let start = out.count - dist
                for i in 0..<len { out.append(out[start + i]) }
            }
        }
    }
}

// MARK: - ZIP

enum ZipReader {
    /// Arquivos do ZIP (lidos pelo diretório central, que tem os tamanhos certos).
    static func files(_ data: Data) throws -> [String: Data] {
        let b = [UInt8](data)
        func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        guard b.count >= 22, b[0] == 0x50, b[1] == 0x4B else { throw XLSXReadError.notZip }
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 22 - 65_535) {
            if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 5, b[i + 3] == 6 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw XLSXReadError.notZip }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var out: [String: Data] = [:]
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x0201_4B50 else { throw XLSXReadError.corrupt("diretório") }
            let method = u16(p + 10)
            let compSize = u32(p + 20), size = u32(p + 24)
            let nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32)
            let local = u32(p + 42)
            let name = String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen
            guard local + 30 <= b.count else { throw XLSXReadError.corrupt(name) }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + compSize <= b.count else { throw XLSXReadError.corrupt(name) }
            let raw = Array(b[start..<(start + compSize)])
            switch method {
            case 0: out[name] = Data(raw)
            case 8: out[name] = Data(try Inflate.inflate(raw, expectedSize: size))
            default: throw XLSXReadError.corrupt("compressão \(method)")
            }
        }
        return out
    }
}

// MARK: - Planilha

public enum XLSXReader {
    public enum Value: Equatable, Sendable {
        case text(String)
        case number(Double)

        public var number: Double? {
            switch self {
            case let .number(v): v
            case let .text(t): Double(t.replacingOccurrences(of: ",", with: "."))
            }
        }

        public var text: String {
            switch self {
            case let .text(t): t
            case let .number(v): v == v.rounded() ? String(Int(v)) : String(v)
            }
        }
    }

    public struct Table: Sendable {
        public var name: String
        /// Linhas na ordem; cada uma com as células pela coluna (0 = A).
        public var rows: [[Int: Value]]
    }

    private static func unescape(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var t = s.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&apos;", with: "'")
        t = t.replacingPattern("&#(\\d+);") { m in
            let n = Int(m.dropFirst(2).dropLast()) ?? 63
            return String(UnicodeScalar(UInt32(n)).map(Character.init) ?? "?")
        }
        return t.replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func attr(_ tag: String, _ name: String) -> String? {
        tag.firstMatch("\\b\(name)=\"([^\"]*)\"")?.groups.first ?? nil
    }

    static func column(_ ref: String) -> Int {
        var n = 0
        for ch in ref.unicodeScalars {
            guard ch.value >= 65, ch.value <= 90 else { break }
            n = n * 26 + Int(ch.value - 64)
        }
        return n - 1
    }

    public static func read(_ data: Data) throws -> [Table] {
        let files = try ZipReader.files(data)
        guard let wb = files["xl/workbook.xml"].map({ String(decoding: $0, as: UTF8.self) }) else {
            throw XLSXReadError.notSpreadsheet
        }
        let rels = files["xl/_rels/workbook.xml.rels"].map { String(decoding: $0, as: UTF8.self) } ?? ""
        var targets: [String: String] = [:]
        for tag in rels.allMatches("<Relationship\\b[^>]*>") {
            if let id = attr(tag, "Id"), let t = attr(tag, "Target") { targets[id] = t }
        }
        var shared: [String] = []
        if let sst = files["xl/sharedStrings.xml"].map({ String(decoding: $0, as: UTF8.self) }) {
            for si in sst.allMatches("<si>[\\s\\S]*?</si>|<si/>") {
                shared.append(unescape(si.allMatches("<t\\b[^>]*>[\\s\\S]*?</t>").map {
                    $0.replacingPattern("^<t\\b[^>]*>", with: "").replacingPattern("</t>$", with: "")
                }.joined()))
            }
        }
        var tables: [Table] = []
        for (i, tag) in wb.allMatches("<sheet\\b[^>]*>").enumerated() {
            let name = unescape(attr(tag, "name") ?? "Planilha \(i + 1)")
            var path = attr(tag, "r:id").flatMap { targets[$0] } ?? "worksheets/sheet\(i + 1).xml"
            if path.hasPrefix("/") { path = String(path.dropFirst()) } else { path = "xl/" + path }
            guard let xml = files[path].map({ String(decoding: $0, as: UTF8.self) }) else { continue }
            var rows: [[Int: Value]] = []
            for row in xml.allMatches("<row\\b[^>]*/>|<row\\b[^>]*>[\\s\\S]*?</row>") {
                var cells: [Int: Value] = [:]
                var next = 0
                for cell in row.allMatches("<c\\b[^>]*/>|<c\\b[^>]*>[\\s\\S]*?</c>") {
                    let open = cell.firstMatch("^<c\\b[^>]*>").map { String(cell[$0.range]) } ?? cell
                    let col = attr(open, "r").map(column) ?? next
                    next = col + 1
                    let type = attr(open, "t") ?? "n"
                    if type == "inlineStr" {
                        let t = cell.allMatches("<t\\b[^>]*>[\\s\\S]*?</t>").map {
                            $0.replacingPattern("^<t\\b[^>]*>", with: "").replacingPattern("</t>$", with: "")
                        }.joined()
                        cells[col] = .text(unescape(t))
                        continue
                    }
                    guard let v = cell.firstMatch("<v>([\\s\\S]*?)</v>")?.groups.first ?? nil else { continue }
                    switch type {
                    case "s": if let idx = Int(v), idx < shared.count { cells[col] = .text(shared[idx]) }
                    case "str", "e": cells[col] = .text(unescape(v))
                    case "b": cells[col] = .number(v == "1" ? 1 : 0)
                    default: if let d = Double(v) { cells[col] = .number(d) }
                    }
                }
                rows.append(cells)
            }
            tables.append(Table(name: name, rows: rows))
        }
        guard !tables.isEmpty else { throw XLSXReadError.notSpreadsheet }
        return tables
    }
}
