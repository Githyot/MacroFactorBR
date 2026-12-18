import HeavyFactorCore
import SwiftUI

/// Perfil › Claude: liga o conector (cópia dos dados no Supabase para o Claude ler e registrar).
struct ClaudeConnectorView: View {
    @Environment(AppStore.self) private var store
    @Environment(CloudSyncService.self) private var cloud
    @State private var projectURL = ""
    @State private var anonKey = ""
    @State private var email = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var busy = false
    @State private var error: String?
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                Text("Com o conector ligado, o Claude consegue ver seu diário, pesagens, metas e treinos, e registrar refeições e pesagens por você numa conversa. O app manda uma cópia dos dados para o servidor do conector e traz de volta o que o Claude gravar.")
                    .font(.subheadline)
                Text("O backup em arquivos no iCloud Drive continua funcionando do mesmo jeito.")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            if store.state.cloud.enabled {
                connectedSection
            } else {
                loginSection
            }

            if let error {
                Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            }
        }
        .navigationTitle("Claude")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .onAppear {
            let c = store.state.cloud
            projectURL = c.projectURL.isEmpty ? (Bundle.main.object(forInfoDictionaryKey: "HFSupabaseURL") as? String ?? "") : c.projectURL
            anonKey = c.anonKey.isEmpty ? (Bundle.main.object(forInfoDictionaryKey: "HFSupabaseAnonKey") as? String ?? "") : c.anonKey
            email = c.email
        }
        .confirmationDialog("Apagar a cópia do servidor?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Desligar e apagar a cópia", role: .destructive) { run { try await cloud.disconnect(store: store, deleteRemote: true) } }
            Button("Só desligar") { run { try await cloud.disconnect(store: store, deleteRemote: false) } }
        } message: {
            Text("Os dados deste iPhone não mudam. Apagando a cópia, o Claude deixa de ver seus dados.")
        }
    }

    private var loginSection: some View {
        Group {
            Section {
                TextField("https://xxxx.supabase.co", text: $projectURL)
                    .textContentType(.URL).keyboardType(.URL)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Chave pública (anon)", text: $anonKey, axis: .vertical)
                    .lineLimit(1...3)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.footnote.monospaced())
            } header: {
                Text("Servidor do conector")
            } footer: {
                Text("O mesmo projeto Supabase do conector. Os dois valores ficam em Project Settings › API.")
            }

            Section("Entrar") {
                TextField("seu@email.com", text: $email)
                    .textContentType(.emailAddress).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if codeSent {
                    Label("Abra o e-mail neste iPhone e toque no link: o app volta e liga o conector sozinho. Se o e-mail trouxer um código de 6 dígitos, digite abaixo.",
                          systemImage: "envelope.open")
                        .font(.footnote).foregroundStyle(.secondary)
                    if case .failed(let msg) = cloud.status {
                        Text(msg).font(.footnote).foregroundStyle(.red)
                    }
                    TextField("Código do e-mail", text: $code)
                        .textContentType(.oneTimeCode).keyboardType(.numberPad)
                    Button("Entrar e ligar o conector", systemImage: "checkmark.circle") {
                        run { try await cloud.verify(store: store, code: code) }
                    }
                    .disabled(code.count < 6)
                    Button("Mandar outro código") { sendCode() }
                } else {
                    Button("Receber link por e-mail", systemImage: "envelope") { sendCode() }
                        .disabled(projectURL.isEmpty || anonKey.isEmpty || !email.contains("@"))
                }
            }
        }
    }

    private var connectedSection: some View {
        Group {
            Section("Conectado") {
                LabeledContent("Conta", value: store.state.cloud.email)
                LabeledContent("Última sincronização") {
                    if let d = store.state.cloud.lastSyncAt {
                        Text(d.formatted(.relative(presentation: .named).locale(Locale(identifier: "pt_BR"))))
                    } else {
                        Text("Ainda não")
                    }
                }
                statusRow
                Button("Sincronizar agora", systemImage: "arrow.triangle.2.circlepath") {
                    run { await cloud.sync(store) }
                }
            }
            Section {
                Button("Desligar o conector", role: .destructive) { confirmDelete = true }
            } footer: {
                Text("A cópia é atualizada sozinha alguns segundos depois de cada mudança e quando você abre o app.")
            }
        }
    }

    @ViewBuilder private var statusRow: some View {
        switch cloud.status {
        case .working: HStack { ProgressView(); Text("Sincronizando…") }
        case .ok: Label("Tudo em dia", systemImage: "checkmark.icloud").foregroundStyle(.green)
        case .failed(let msg): Label(msg, systemImage: "exclamationmark.icloud").foregroundStyle(.orange)
        case .idle: EmptyView()
        }
    }

    private func sendCode() {
        run {
            try await cloud.sendCode(store: store, projectURL: projectURL, anonKey: anonKey, email: email)
            codeSent = true
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        error = nil
        Task {
            do { try await work() } catch { self.error = error.localizedDescription }
            busy = false
        }
    }
}
