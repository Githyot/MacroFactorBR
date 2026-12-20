import Foundation
import HeavyFactorCore
import Observation

/// Backup automático em arquivos JSON numa pasta escolhida pela pessoa (ex.: iCloud Drive › HeavyFactor).
/// Um arquivo por dia (HeavyFactor-backup-AAAA-MM-DD.json), os 30 mais recentes ficam guardados.
/// Usa acesso à pasta por "bookmark" (não precisa de capability de iCloud, funciona com conta Apple gratuita).
@MainActor
@Observable
final class BackupService {
    var isWorking = false
    var lastError: String?
    /// Aviso de sucesso (ex.: depois de restaurar).
    var notice: String?
    var backups: [URL] = []

    @ObservationIgnored private var pending: Task<Void, Never>?

    /// Chamado a cada alteração: espera 20 s sem mudanças e copia.
    func scheduleBackup(_ store: AppStore) {
        guard store.state.autoBackup, store.state.backupBookmark != nil else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            await self?.backupNow(store)
        }
    }

    /// Copia imediatamente (ao ir para segundo plano e no botão "Fazer backup agora").
    func backupNow(_ store: AppStore) async {
        pending?.cancel()
        guard let bookmark = store.state.backupBookmark else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            // Codificar tudo (centenas de treinos) fora da thread da tela.
            let snapshot = store.state
            let data = try await Task.detached(priority: .utility) { try AppStore.backupData(of: snapshot) }.value
            let name = BackupFiles.name(for: DayKey.today)
            let refreshed = try await Task.detached(priority: .utility) {
                try BackupService.withFolder(bookmark) { (folder: URL) -> Void in
                    try BackupService.coordinatedWrite(data, to: folder.appendingPathComponent(name))
                    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
                    for old in BackupFiles.toDelete(names) {
                        try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
                    }
                }.0
            }.value
            if let refreshed { store.setBackupFolder(bookmark: refreshed, name: store.state.backupFolderName) }
            store.markBackedUp()
            lastError = nil
        } catch {
            lastError = "Não consegui salvar o backup: \(error.localizedDescription). Escolha a pasta de novo."
        }
    }

    /// Pasta escolhida no seletor de arquivos: guarda o acesso permanente e já faz o primeiro backup.
    func choose(folder: URL, store: AppStore) async {
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        do {
            let bookmark = try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            store.setBackupFolder(bookmark: bookmark, name: folder.lastPathComponent)
            await backupNow(store)
            await listBackups(store)
        } catch {
            lastError = "Não consegui acessar a pasta: \(error.localizedDescription)"
        }
    }

    func listBackups(_ store: AppStore) async {
        guard let bookmark = store.state.backupBookmark else { backups = []; return }
        let found: [URL] = (try? await Task.detached {
            try BackupService.withFolder(bookmark) { folder -> [URL] in
                let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
                return names.filter { BackupFiles.day(fromName: $0) != nil }.sorted(by: >).map { folder.appendingPathComponent($0) }
            }.1
        }.value) ?? []
        backups = found
    }

    /// Lê um backup (da pasta do app ou escolhido no seletor de arquivos) e substitui os dados atuais.
    func restore(_ url: URL, store: AppStore) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let bookmark = store.state.backupBookmark
            let data = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if ok { return try BackupService.coordinatedRead(url) }
                // Arquivo dentro da pasta de backup: o acesso vem do bookmark da pasta.
                guard let bookmark else { return try BackupService.coordinatedRead(url) }
                return try BackupService.withFolder(bookmark) { _ in try BackupService.coordinatedRead(url) }.1
            }.value
            try store.restore(from: data)
            lastError = nil
            notice = "Backup restaurado."
        } catch {
            notice = nil
            lastError = "Este arquivo não é um backup válido do HeavyFactor (\(error.localizedDescription))."
        }
    }

    // MARK: - Arquivos

    /// Abre a pasta do bookmark. Devolve um bookmark novo se o antigo ficou desatualizado.
    nonisolated static func withFolder<T>(_ bookmark: Data, _ body: (URL) throws -> T) throws -> (Data?, T) {
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        let result = try body(folder)
        let refreshed = stale ? try? folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) : nil
        return (refreshed, result)
    }

    /// Escrita coordenada: o iCloud Drive não pega o arquivo pela metade.
    nonisolated static func coordinatedWrite(_ data: Data, to url: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { target in
            do { try data.write(to: target, options: .atomic) } catch { writeError = error }
        }
        if let e = coordError ?? writeError { throw e }
    }

    nonisolated static func coordinatedRead(_ url: URL) throws -> Data {
        var coordError: NSError?
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        // Baixa do iCloud se o arquivo ainda não estiver no aparelho.
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { target in
            result = Result { try Data(contentsOf: target) }
        }
        if let coordError { throw coordError }
        return try result.get()
    }
}
