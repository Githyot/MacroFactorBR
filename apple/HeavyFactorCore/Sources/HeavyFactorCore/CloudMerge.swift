import Foundation

/// Mescla de três vias para a cópia na nuvem (usada pelo conector do Claude).
/// `base` é o que foi enviado da última vez; `local` é o aparelho agora; `remote` é a linha do servidor,
/// que pode ter sido alterada pelo Claude. Quem mudou em relação à base vence; se os dois mudaram, vence o remoto.
public enum CloudMerge {
    nonisolated(unsafe) private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    /// Compara pelo JSON (os modelos não precisam ser Equatable).
    public static func same<T: Encodable>(_ a: T?, _ b: T?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (a?, b?): return (try? encoder.encode(a)) == (try? encoder.encode(b))
        default: return false
        }
    }

    /// Um valor único (ex.: perfil): o remoto vence se mudou desde a base.
    public static func value<T: Encodable>(base: T?, hasBase: Bool, local: T, remote: T) -> T {
        if !hasBase { return remote }
        return same(base, remote) ? local : remote
    }

    /// Coleção com chave. Sem base (primeira vez), junta tudo e o remoto vence nos repetidos.
    public static func keyed<T: Encodable>(base: [String: T]?, local: [String: T], remote: [String: T]) -> [String: T] {
        guard let base else { return local.merging(remote) { _, r in r } }
        var out: [String: T] = [:]
        for k in Set(local.keys).union(remote.keys) {
            let b = base[k], l = local[k], r = remote[k]
            switch (l, r) {
            case let (l?, r?):
                out[k] = same(b, r) ? l : r
            case let (l?, nil):
                // Não está no remoto: foi apagado lá (se existia na base) ou é novo aqui.
                if b == nil || !same(b, l) { out[k] = l }
            case let (nil, r?):
                if b == nil || !same(b, r) { out[k] = r }
            case (nil, nil):
                break
            }
        }
        return out
    }

    /// Lista com chave (ex.: diário por id, pesagens por data). Mantém a ordem local e põe os novos no fim.
    public static func list<T: Encodable>(base: [T]?, local: [T], remote: [T], key: (T) -> String) -> [T] {
        func dict(_ a: [T]) -> [String: T] { Dictionary(a.map { (key($0), $0) }, uniquingKeysWith: { _, b in b }) }
        let merged = keyed(base: base.map(dict), local: dict(local), remote: dict(remote))
        var seen = Set<String>()
        var out: [T] = []
        for item in local + remote {
            let k = key(item)
            guard !seen.contains(k), let m = merged[k] else { continue }
            seen.insert(k)
            out.append(m)
        }
        return out
    }

    /// Conjunto simples (favoritos, dias de treino).
    public static func set(base: Set<String>?, local: Set<String>, remote: Set<String>) -> Set<String> {
        guard let base else { return local.union(remote) }
        let added = local.subtracting(base).union(remote.subtracting(base))
        let removed = base.subtracting(local).union(base.subtracting(remote))
        return base.subtracting(removed).union(added)
    }
}

/// Datas ISO com ou sem milissegundos, ou só o dia (AAAA-MM-DD), como o app Expo e o servidor gravam.
public enum FlexibleDate {
    nonisolated(unsafe) private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    nonisolated(unsafe) private static let fraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    nonisolated(unsafe) private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public static func parse(_ s: String) -> Date? {
        if let d = plain.date(from: s) ?? fraction.date(from: s) { return d }
        // Postgres às vezes manda microssegundos (6 casas): corta para 3.
        if let r = s.range(of: #"\.(\d{3})\d+"#, options: .regularExpression) {
            var t = s
            t.replaceSubrange(r, with: String(s[r].prefix(4)))
            if let d = fraction.date(from: t) { return d }
        }
        if s.count == 10, let d = day.date(from: s) { return d.addingTimeInterval(12 * 3600) }
        return nil
    }

    /// Para usar em `JSONDecoder.dateDecodingStrategy`.
    public static let strategy: JSONDecoder.DateDecodingStrategy = .custom { decoder in
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let d = parse(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Data inválida: \(s)")
        }
        return d
    }
}
