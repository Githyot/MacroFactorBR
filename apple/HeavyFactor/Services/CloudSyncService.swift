import Foundation
import HeavyFactorCore
import Observation
import Security

/// Conector do Claude: quando ligado, mantém uma cópia dos dados na tabela `user_state` do Supabase.
/// O servidor do conector lê e grava essa linha; ao abrir o app, o que o Claude gravou é mesclado aqui.
/// O backup em arquivos (iCloud Drive) continua como está.
@MainActor
@Observable
final class CloudSyncService {
    enum Status: Equatable { case idle, working, ok, failed(String) }

    private(set) var status: Status = .idle
    private var accessToken: String?
    private var accessExpiry = Date.distantPast
    private var pending: Task<Void, Never>?
    private var running = false
    /// Enquanto o próprio serviço altera o estado, as mudanças não agendam outro envio.
    @ObservationIgnored private var applying = false

    private static var baseURL: URL {
        AppStore.defaultURL.deletingLastPathComponent().appendingPathComponent("cloud-base.json")
    }

    // MARK: - Login por código no e-mail

    func report(_ error: Error) { status = .failed(error.localizedDescription) }

    func sendCode(store: AppStore, projectURL: String, anonKey: String, email: String) async throws {
        let url = projectURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let key = anonKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard URL(string: url)?.host != nil else { throw CloudError.message("Endereço do projeto inválido.") }
        guard mail.contains("@") else { throw CloudError.message("E-mail inválido.") }
        silently { store.updateCloud { $0.projectURL = url; $0.anonKey = key; $0.email = mail } }
        // O e-mail padrão do Supabase traz um link (o código só aparece com SMTP próprio):
        // o link volta para o app por heavyfactor://auth-callback com a sessão no fragmento.
        _ = try await call(store, "auth/v1/otp?redirect_to=heavyfactor%3A%2F%2Fauth-callback", method: "POST",
                           json: ["email": mail, "create_user": true], auth: false)
    }

    /// Link do e-mail aberto no iPhone: heavyfactor://auth-callback#access_token=…&refresh_token=…
    func handle(url: URL, store: AppStore) async throws {
        guard url.scheme == "heavyfactor", url.host == "auth-callback" else { return }
        var params: [String: String] = [:]
        for part in (url.fragment ?? url.query ?? "").split(separator: "&") {
            let kv = part.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
            if kv.count == 2 { params[kv[0]] = kv[1] }
        }
        if let err = params["error_description"] ?? params["error"] {
            throw CloudError.message("O link do e-mail não valeu: \(err.replacingOccurrences(of: "+", with: " "))")
        }
        guard let access = params["access_token"], let refresh = params["refresh_token"] else {
            throw CloudError.message("O link não trouxe a sessão. Peça outro e-mail.")
        }
        accessToken = access
        accessExpiry = .now.addingTimeInterval(Double(params["expires_in"] ?? "") ?? 3600)
        Keychain.save(refresh)
        let data = try await call(store, "auth/v1/user", method: "GET")
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any], let id = obj["id"] as? String else {
            throw CloudError.message("Resposta inesperada do servidor.")
        }
        try? FileManager.default.removeItem(at: Self.baseURL)
        silently { store.updateCloud { $0.userId = id; $0.enabled = true; $0.lastRemoteStamp = nil } }
        await sync(store)
    }

    func verify(store: AppStore, code: String) async throws {
        let c = store.state.cloud
        let data = try await call(store, "auth/v1/verify", method: "POST",
                                  json: ["type": "email", "email": c.email, "token": code.trimmingCharacters(in: .whitespaces)], auth: false)
        let userId = try takeSession(data)
        try? FileManager.default.removeItem(at: Self.baseURL)
        silently { store.updateCloud { $0.userId = userId; $0.enabled = true; $0.lastRemoteStamp = nil } }
        await sync(store)
    }

    /// Desliga o conector. Com `deleteRemote`, apaga também a cópia do servidor.
    func disconnect(store: AppStore, deleteRemote: Bool) async throws {
        if deleteRemote, let uid = store.state.cloud.userId {
            _ = try await call(store, "rest/v1/user_state?user_id=eq.\(uid)", method: "DELETE")
        }
        pending?.cancel()
        accessToken = nil
        Keychain.delete()
        try? FileManager.default.removeItem(at: Self.baseURL)
        silently { store.updateCloud { $0.enabled = false; $0.userId = nil; $0.lastRemoteStamp = nil } }
        status = .idle
    }

    // MARK: - Sincronização

    /// Chamado a cada alteração: envia 5 s depois da última.
    func schedule(_ store: AppStore) {
        guard !applying, store.state.cloud.enabled else { return }
        pending?.cancel()
        // Durante o treino não envia a cada série: manda tudo quando o treino acabar.
        if store.state.activeWorkout != nil { return }
        pending = Task { [weak self, weak store] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self, let store else { return }
            await self.sync(store)
        }
    }

    /// Busca a linha do servidor, mescla o que o Claude gravou e envia o que mudou aqui.
    func sync(_ store: AppStore) async {
        guard store.state.cloud.enabled, let uid = store.state.cloud.userId, !running else { return }
        running = true
        status = .working
        defer { running = false }
        do {
            // Tudo que mexe no JSON inteiro (treinos, diário importado…) roda fora da thread da tela:
            // antes isso travava o app alguns segundos depois de qualquer mudança.
            let rowData = try await call(store, "rest/v1/user_state?select=data,updated_at&user_id=eq.\(uid)", method: "GET")
            let lastStamp = store.state.cloud.lastRemoteStamp
            let localBefore = store.state
            let baseData = loadBase()
            let pulled = try await Task.detached(priority: .utility) { () throws -> Pulled in
                try CloudSyncService.pull(rowData: rowData, lastStamp: lastStamp, local: localBefore, baseData: baseData)
            }.value
            var reference = baseData
            if let merged = pulled.merged, let stamp = pulled.stamp, let remoteRef = pulled.remotePayload {
                // O Claude (ou outro aparelho) gravou depois do nosso último envio.
                silently {
                    store.applyCloudMerge(merged)
                    store.applyLatestWeightToProfile()
                    store.updateCloud { $0.lastRemoteStamp = stamp }
                }
                reference = remoteRef
                saveBase(remoteRef)
            }

            let current = store.state
            let now = Date()
            let iso = ISO8601DateFormatter().string(from: now)
            let (mine, upload) = try await Task.detached(priority: .utility) { () throws -> (Data, Data) in
                let mine = try current.cloudPayload()
                let payload = try current.cloudPayload(updatedAt: now)
                // Corpo montado em bytes: [{"user_id":…,"updated_at":…,"data":<payload>}]
                var body = Data("[{\"user_id\":\"\(uid)\",\"updated_at\":\"\(iso)\",\"data\":".utf8)
                body.append(payload)
                body.append(Data("}]".utf8))
                return (mine, body)
            }.value
            if !pulled.hasRow || mine != reference {
                let resp = try await call(store, "rest/v1/user_state?on_conflict=user_id", method: "POST",
                                          body: upload,
                                          prefer: "resolution=merge-duplicates,return=representation")
                let written = (try? JSONSerialization.jsonObject(with: resp) as? [[String: Any]])?.first?["updated_at"] as? String
                saveBase(mine)
                silently { store.updateCloud { $0.lastRemoteStamp = written ?? iso; $0.lastSyncAt = .now } }
            } else {
                silently { store.updateCloud { $0.lastSyncAt = .now } }
            }
            status = .ok
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    struct Pulled {
        var hasRow = false
        var stamp: String?
        var merged: PersistedState?
        var remotePayload: Data?
    }

    /// Lê a linha do servidor e, se o Claude mudou algo, já devolve a mescla pronta (roda fora da tela).
    nonisolated static func pull(rowData: Data, lastStamp: String?, local: PersistedState, baseData: Data?) throws -> Pulled {
        let rows = (try JSONSerialization.jsonObject(with: rowData) as? [[String: Any]]) ?? []
        guard let row = rows.first else { return Pulled() }
        var out = Pulled(hasRow: true, stamp: row["updated_at"] as? String)
        if let stamp = out.stamp, stamp != lastStamp, let obj = row["data"] {
            let remoteData = try JSONSerialization.data(withJSONObject: obj)
            let (remote, failed) = try PersistedState.decodeRemote(remoteData)
            let base = baseData.flatMap { try? PersistedState.decodeRemote($0).state }
            out.merged = PersistedState.merged(base: base, local: local, remote: remote, failed: failed)
            out.remotePayload = try remote.cloudPayload()
        }
        return out
    }

    // MARK: - Rede

    // MARK: - Base de alimentos do HeavyFactor

    /// Consulta a base de alimentos (funções do banco). nil = conector desligado, sem internet ou erro:
    /// quem chama segue com a base embutida e a Open Food Facts.
    func catalog(_ store: AppStore, _ function: String, _ params: [String: Any]) async -> [CatalogHit]? {
        let c = store.state.cloud
        guard c.enabled, !c.projectURL.isEmpty, !c.anonKey.isEmpty else { return nil }
        do {
            let data = try await call(store, "rest/v1/rpc/\(function)", method: "POST", json: params, timeout: 8)
            return try FoodCatalog.decode(data)
        } catch {
            return nil
        }
    }

    private func silently(_ work: () -> Void) {
        applying = true
        work()
        applying = false
    }

    private func call(_ store: AppStore, _ path: String, method: String, json: Any? = nil, body: Data? = nil,
                      auth: Bool = true, prefer: String? = nil, retry: Bool = true,
                      timeout: TimeInterval = 30) async throws -> Data {
        let c = store.state.cloud
        guard let url = URL(string: "\(c.projectURL)/\(path)") else { throw CloudError.message("Endereço do projeto inválido.") }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue(c.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if auth { req.setValue("Bearer \(try await token(store))", forHTTPHeaderField: "Authorization") }
        if let json { req.httpBody = try JSONSerialization.data(withJSONObject: json) }
        if let body { req.httpBody = body }
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401, auth, retry {
            accessToken = nil
            return try await call(store, path, method: method, json: json, body: body, auth: auth, prefer: prefer, retry: false,
                                  timeout: timeout)
        }
        guard (200..<300).contains(code) else { throw CloudError.server(code, data) }
        return data
    }

    private func token(_ store: AppStore) async throws -> String {
        if let t = accessToken, accessExpiry > .now.addingTimeInterval(60) { return t }
        guard let refresh = Keychain.read() else {
            silently { store.updateCloud { $0.enabled = false } }
            throw CloudError.message("Sessão expirada. Entre de novo com o código do e-mail.")
        }
        let data = try await call(store, "auth/v1/token?grant_type=refresh_token", method: "POST",
                                  json: ["refresh_token": refresh], auth: false)
        _ = try takeSession(data)
        return accessToken!
    }

    /// Guarda os tokens da resposta de login e devolve o id do usuário.
    private func takeSession(_ data: Data) throws -> String {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = obj["access_token"] as? String,
              let refresh = obj["refresh_token"] as? String,
              let user = obj["user"] as? [String: Any], let id = user["id"] as? String
        else { throw CloudError.message("Resposta inesperada do servidor.") }
        accessToken = access
        accessExpiry = .now.addingTimeInterval((obj["expires_in"] as? Double) ?? 3600)
        Keychain.save(refresh)
        return id
    }

    private func loadBase() -> Data? { try? Data(contentsOf: Self.baseURL) }
    private func saveBase(_ d: Data) { try? d.write(to: Self.baseURL, options: [.atomic, .completeFileProtection]) }
}

enum CloudError: LocalizedError {
    case message(String)
    case server(Int, Data)

    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        case let .server(code, data):
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let msg = obj.flatMap { ($0["msg"] ?? $0["error_description"] ?? $0["message"] ?? $0["error"]) as? String }
            if code == 403 || msg?.localizedCaseInsensitiveContains("expired") == true {
                return "Código inválido ou vencido. Peça outro."
            }
            return msg.map { "Servidor (\(code)): \($0)" } ?? "Erro do servidor (\(code))."
        }
    }
}

/// Token de renovação da sessão guardado no Keychain (só neste aparelho).
enum Keychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "br.heavyfactor.cloud",
        kSecAttrAccount as String: "refresh_token",
    ]

    static func save(_ value: String) {
        delete()
        var q = query
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}
