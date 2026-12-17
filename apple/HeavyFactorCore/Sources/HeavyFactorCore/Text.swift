import Foundation

/// Atalhos de expressão regular (NSRegularExpression, mesma sintaxe da versão TypeScript).
enum RX {
    nonisolated(unsafe) private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    static func make(_ pattern: String) -> NSRegularExpression {
        lock.lock(); defer { lock.unlock() }
        if let r = cache[pattern] { return r }
        // swiftlint:disable:next force_try
        let r = try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
        cache[pattern] = r
        return r
    }
}

extension String {
    var fullRange: NSRange { NSRange(startIndex..., in: self) }

    func has(_ pattern: String) -> Bool {
        RX.make(pattern).firstMatch(in: self, range: fullRange) != nil
    }

    /// Primeira ocorrência: posição (em Character) logo após o trecho e os grupos capturados.
    func firstMatch(_ pattern: String) -> (range: Range<String.Index>, groups: [String?])? {
        guard let m = RX.make(pattern).firstMatch(in: self, range: fullRange),
              let r = Range(m.range, in: self) else { return nil }
        var groups: [String?] = []
        if m.numberOfRanges > 1 {
            for i in 1..<m.numberOfRanges {
                groups.append(Range(m.range(at: i), in: self).map { String(self[$0]) })
            }
        }
        return (r, groups)
    }

    func allMatches(_ pattern: String) -> [String] {
        RX.make(pattern).matches(in: self, range: fullRange).compactMap { m in
            Range(m.range, in: self).map { String(self[$0]) }
        }
    }

    func replacingPattern(_ pattern: String, with template: String) -> String {
        RX.make(pattern).stringByReplacingMatches(in: self, range: fullRange, withTemplate: template)
    }

    func replacingPattern(_ pattern: String, using transform: (String) -> String) -> String {
        let matches = RX.make(pattern).matches(in: self, range: fullRange)
        var out = self
        for m in matches.reversed() {
            guard let r = Range(m.range, in: out) else { continue }
            out.replaceSubrange(r, with: transform(String(out[r])))
        }
        return out
    }

    /// Sem acentos (remove as marcas combinantes U+0300–U+036F) e em minúsculas.
    var withoutAccents: String {
        let scalars = decomposedStringWithCanonicalMapping.unicodeScalars.filter { !(0x300...0x36F).contains($0.value) }
        return String(String.UnicodeScalarView(scalars)).lowercased()
    }
}

/// Número com vírgula ou ponto decimal ("6,5" → 6.5).
func parseDecimal(_ s: String) -> Double? {
    Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
}
