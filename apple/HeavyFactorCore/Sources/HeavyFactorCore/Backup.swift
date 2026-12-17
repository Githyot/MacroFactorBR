import Foundation

/// Nomes e rotação dos arquivos de backup automático (um por dia, guarda os mais recentes).
public enum BackupFiles {
    public static let prefix = "HeavyFactor-backup-"
    public static let ext = "json"
    public static let keep = 30

    public static func name(for day: String) -> String { "\(prefix)\(day).\(ext)" }

    /// Dia do backup a partir do nome do arquivo (nil se não for um backup do app).
    public static func day(fromName name: String) -> String? {
        guard name.hasPrefix(prefix), name.hasSuffix(".\(ext)") else { return nil }
        let day = String(name.dropFirst(prefix.count).dropLast(ext.count + 1))
        return day.has("^\\d{4}-\\d{2}-\\d{2}$") ? day : nil
    }

    /// Backups do app que passaram do limite (os mais antigos). Arquivos de outros nomes nunca entram.
    public static func toDelete(_ names: [String], keep: Int = keep) -> [String] {
        let ours = names.compactMap { n in day(fromName: n).map { (n, $0) } }.sorted { $0.1 > $1.1 }
        return ours.dropFirst(keep).map(\.0)
    }
}
