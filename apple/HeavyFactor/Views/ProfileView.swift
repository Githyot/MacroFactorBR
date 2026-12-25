import HeavyFactorCore
import SwiftUI
import UniformTypeIdentifiers

/// Perfil: dados do corpo, conexão com o Apple Saúde e histórico de pesagens.
struct ProfileView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(BackupService.self) private var backup
    @State private var showWeight = false
    @State private var editing = false
    @State private var confirmReset = false
    /// Um só seletor de arquivos (dois .fileImporter na mesma tela não funcionam juntos).
    @State private var showImporter = false
    @State private var importType: UTType = .json
    @State private var restoreCandidate: URL?
    @AppStorage("sugarLimitPct") private var sugarLimitPct = 10
    @AppStorage("stepGoal") private var stepGoal = 0

    var body: some View {
        NavigationStack {
            Form {
                if let p = store.profile {
                    Section("Você") {
                        LabeledContent("Peso de tendência", value: "\(formatNumber(store.trendWeight ?? p.weightKg, digits: 1)) kg")
                        if let last = store.sortedWeights.last {
                            LabeledContent("Última pesagem", value: "\(formatNumber(last.kg, digits: 1)) kg · \(dayLabel(last.date))")
                        }
                        LabeledContent("Altura", value: "\(formatNumber(p.heightCm)) cm")
                        LabeledContent("Idade", value: "\(TargetsMath.age(birthDate: p.birthDate)) anos")
                        if let bf = p.bodyFatPct { LabeledContent("Gordura corporal", value: "\(formatNumber(bf, digits: 1))%") }
                        LabeledContent("Atividade", value: p.activity.label)
                        Button("Editar perfil", systemImage: "pencil") { editing = true }
                    }
                }

                healthSection

                Section {
                    Picker(selection: $sugarLimitPct) {
                        Text("5% das calorias (ideal)").tag(5)
                        Text("10% das calorias (máximo)").tag(10)
                    } label: {
                        Label("Limite de açúcar", systemImage: "exclamationmark.triangle")
                    }
                } footer: {
                    Text("Açúcar é um teto, não uma meta: quanto menos, melhor. A OMS recomenda no máximo 10% das calorias do dia em açúcar adicionado e diz que abaixo de 5% é ainda melhor. O açúcar da fruta inteira e o do leite não fazem mal e não aparecem: o app mostra só o açúcar adicionado (do rótulo).")
                }

                if let p = store.profile {
                    let age = TargetsMath.age(birthDate: p.birthDate)
                    let auto = StepGoal.suggested(goal: p.goal, age: age)
                    Section {
                        Picker(selection: $stepGoal) {
                            Text("Automática (\(formatNumber(Double(auto))))").tag(0)
                            ForEach(Array(stride(from: 5_000, through: 15_000, by: 1_000)), id: \.self) { n in
                                Text(formatNumber(Double(n))).tag(n)
                            }
                        } label: {
                            Label("Meta de passos", systemImage: "figure.walk")
                        }
                    } footer: {
                        Text("Sugerida pelo seu objetivo (\(p.goal.label.lowercased())) e idade. \(StepGoal.reason(goal: p.goal, age: age)) Fonte: Paluch et al., Lancet Public Health, 2022.")
                    }
                }

                Section {
                    NavigationLink { SupplementsView() } label: { Label("Suplementação", systemImage: "pills") }
                    NavigationLink { ShoppingListView() } label: { Label("Lista de compras", systemImage: "cart") }
                    NavigationLink { HevyImportView() } label: { Label("Importar do Hevy", systemImage: "square.and.arrow.down.on.square") }
                    NavigationLink { MacroFactorImportView() } label: { Label("Importar do MacroFactor", systemImage: "tablecells") }
                    NavigationLink { ClaudeConnectorView() } label: {
                        LabeledContent {
                            Text(store.state.cloud.enabled ? "Ligado" : "Desligado")
                        } label: {
                            Label("Claude", systemImage: "sparkles")
                        }
                    }
                    if store.state.healthSync {
                        Toggle(isOn: Binding(get: { store.state.workoutsToHealth }, set: { v in store.update { $0.workoutsToHealth = v } })) {
                            Label("Gravar treinos no Saúde", systemImage: "figure.strengthtraining.traditional")
                        }
                        if store.state.workoutsToHealth {
                            Button {
                                Task { await health.sendWorkouts(from: store, days: nil) }
                            } label: {
                                HStack {
                                    Label("Enviar treinos do app agora", systemImage: "arrow.up.heart")
                                    Spacer()
                                    if health.isSendingWorkouts { ProgressView() }
                                }
                            }
                            .disabled(health.isSendingWorkouts)
                            if let err = health.workoutsError {
                                Text(err).font(.footnote).foregroundStyle(.red)
                            } else if let msg = health.workoutsStatus {
                                Text(msg).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    if store.state.healthSync, store.state.workoutsToHealth {
                        Text("Cada treino concluído vai para o Apple Saúde com o nome da rotina, a duração e as calorias, e aparece no app Fitness. Os importados do Hevy ficam de fora, porque o Hevy já os mandou.")
                    }
                }

                backupSection

                foodBasesSection

                Section {
                    Button("Registrar peso", systemImage: "plus") { showWeight = true }
                    ForEach(store.sortedWeights.reversed()) { w in
                        HStack {
                            Text(DayKey.date(w.date).formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "pt_BR"))))
                            if w.source == .health {
                                Image(systemName: "heart.fill").foregroundStyle(.pink).font(.caption)
                                    .accessibilityLabel("Do Apple Saúde")
                            }
                            Spacer(minLength: 8)
                            Text("\(formatNumber(w.kg, digits: 1)) kg").monospacedDigit()
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                store.removeWeight(w.date)
                                if store.state.healthSync { Task { try? await health.deleteOwnWeights(on: w.date) } }
                            } label: { Label("Apagar", systemImage: "trash") }
                        }
                    }
                } header: {
                    Text("Pesagens")
                } footer: {
                    Text("Apagar aqui remove do Apple Saúde só a pesagem que o HeavyFactor gravou; as da balança continuam lá.")
                }

                Section {
                    Button("Apagar todos os dados do app", role: .destructive) { confirmReset = true }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Perfil")
            .toolbar { ToolbarItem(placement: .topBarLeading) { ModeMenu() } }
            .sheet(isPresented: $showWeight) { WeightLogSheet() }
            .sheet(isPresented: $editing) {
                NavigationStack { ProfileForm(isOnboarding: false) }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [importType]) { result in
                guard case let .success(url) = result else { return }
                if importType == .folder {
                    Task { await backup.choose(folder: url, store: store) }
                } else {
                    // Espera o seletor de arquivos fechar antes de abrir o alerta.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(600))
                        restoreCandidate = url
                    }
                }
            }
            // Alerta, não confirmationDialog: dois confirmationDialog na mesma tela fazem o primeiro
            // nunca aparecer (era por isso que "Restaurar" não fazia nada).
            .alert("Restaurar este backup?",
                   isPresented: Binding(get: { restoreCandidate != nil }, set: { if !$0 { restoreCandidate = nil } })) {
                Button("Restaurar", role: .destructive) {
                    if let url = restoreCandidate { Task { await backup.restore(url, store: store) } }
                    restoreCandidate = nil
                }
                Button("Cancelar", role: .cancel) { restoreCandidate = nil }
            } message: {
                Text("Os dados atuais deste iPhone serão substituídos pelos do backup.")
            }
            .task { await backup.listBackups(store) }
            .confirmationDialog("Apagar perfil, diário, alimentos e pesagens deste aparelho?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Apagar tudo", role: .destructive) { store.resetAll() }
            }
        }
    }

    /// Bases de alimentos e de onde vêm (crédito obrigatório da Open Food Facts).
    private var foodBasesSection: some View {
        Section {
            LabeledContent("TACO (Unicamp)", value: "\(FoodDatabase.builtIn.count) alimentos")
            LabeledContent("Produtos do Brasil (Open Food Facts)", value: "embutidos")
        } header: {
            Text("Bases de alimentos")
        } footer: {
            Text("Fontes: TACO, 4ª ed., NEPA/Unicamp. \(OfflineFoodBase.attribution)")
        }
    }

    private var healthSection: some View {
        Section {
            if health.isAvailable {
                Toggle(isOn: Binding(get: { store.state.healthSync }, set: { on in Task { await setHealth(on) } })) {
                    Label("Apple Saúde", systemImage: "heart.text.square")
                }
                Toggle("Metas acompanham o peso", isOn: Binding(get: { store.state.autoWeightFromLog }, set: { store.setAutoWeight($0) }))
                if store.state.healthSync {
                    Button {
                        Task { await health.sync(into: store) }
                    } label: {
                        HStack {
                            Label("Sincronizar agora", systemImage: "arrow.triangle.2.circlepath")
                            Spacer()
                            if health.isSyncing { ProgressView() }
                        }
                    }
                    if let last = store.state.lastHealthSync {
                        LabeledContent("Última leitura", value: last.formatted(.relative(presentation: .named).locale(Locale(identifier: "pt_BR"))))
                    }
                }
                if let err = health.lastError { Text(err).font(.footnote).foregroundStyle(.red) }
                NavigationLink { ShortcutsHelpView() } label: {
                    Label("Copiar o peso do Saúde pelo Atalhos", systemImage: "square.2.layers.3d")
                }
            } else {
                Text("O Apple Saúde não está disponível neste aparelho.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Integrações")
        } footer: {
            Text("Com o Saúde ligado, o app lê seu peso (inclusive de balanças inteligentes), grava as pesagens feitas aqui e recalcula calorias e macros sozinho. O peso do perfil segue o peso de tendência, que ignora oscilações de água e sal.")
        }
    }

    private var backupSection: some View {
        Section {
            if let folder = store.state.backupFolderName {
                LabeledContent("Pasta", value: folder)
                Toggle("Backup automático", isOn: Binding(get: { store.state.autoBackup }, set: { store.setAutoBackup($0) }))
                Button {
                    Task {
                        await backup.backupNow(store)
                        await backup.listBackups(store)
                    }
                } label: {
                    HStack {
                        Label("Fazer backup agora", systemImage: "arrow.up.doc")
                        Spacer()
                        if backup.isWorking { ProgressView() }
                    }
                }
                if let last = store.state.lastBackupAt {
                    LabeledContent("Último backup", value: last.formatted(.relative(presentation: .named).locale(Locale(identifier: "pt_BR"))))
                }
                if !backup.backups.isEmpty {
                    Menu {
                        ForEach(backup.backups, id: \.self) { url in
                            Button(BackupFiles.day(fromName: url.lastPathComponent).map { DayKey.date($0).formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "pt_BR"))) } ?? url.lastPathComponent) {
                                restoreCandidate = url
                            }
                        }
                    } label: {
                        Label("Restaurar um backup da pasta", systemImage: "clock.arrow.circlepath")
                    }
                }
                Button("Trocar pasta", systemImage: "folder") { importType = .folder; showImporter = true }
            } else {
                Button("Escolher pasta no iCloud Drive", systemImage: "icloud.and.arrow.up") { importType = .folder; showImporter = true }
            }
            Button("Restaurar de um arquivo…", systemImage: "doc.badge.arrow.up") { importType = .json; showImporter = true }
            if let err = backup.lastError { Text(err).font(.footnote).foregroundStyle(.red) }
            if let ok = backup.notice { Label(ok, systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(.green) }
        } header: {
            Text("Backup")
        } footer: {
            Text("Escolha uma pasta no iCloud Drive (ex.: iCloud Drive › HeavyFactor). O app salva um arquivo por dia sozinho, a cada mudança e ao sair do app, e guarda os 30 mais recentes. Em outro iPhone, instale o app e use \"Restaurar\" com a mesma pasta.")
        }
    }

    private func setHealth(_ on: Bool) async {
        if on {
            guard await health.requestAuthorization() else { return }
            store.setHealthSync(true)
            health.startObserving(store)
            await health.sync(into: store)
        } else {
            store.setHealthSync(false)
            health.stopObserving()
        }
    }
}

/// Folha rápida para registrar o peso do dia (grava também no Apple Saúde).
struct WeightLogSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var kg: Double?
    @State private var date = Date.now
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                DecimalField(title: "Peso", value: $kg, unit: "kg")
                DatePicker("Dia", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
                if store.state.healthSync {
                    Label("Também será salvo no Apple Saúde", systemImage: "heart.fill").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Registrar peso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") { Task { await save() } }
                        .disabled(!(20...400).contains(kg ?? 0) || saving)
                }
            }
            .onAppear { kg = store.sortedWeights.last?.kg ?? store.profile?.weightKg }
        }
        .presentationDetents([.medium])
    }

    private func save() async {
        guard let kg else { return }
        saving = true
        let day = DayKey.from(date)
        store.logWeight(kg, date: day)
        if store.state.healthSync {
            do { try await health.saveWeight(kg, on: day) } catch { health.lastError = error.localizedDescription }
        }
        saving = false
        dismiss()
    }
}

/// "hoje", "ontem" ou a data curta (ex.: 18 de dez.).
private func dayLabel(_ day: String) -> String {
    if day == DayKey.today { return "hoje" }
    if day == DayKey.adding(-1, to: DayKey.today) { return "ontem" }
    return DayKey.date(day).formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "pt_BR")))
}
