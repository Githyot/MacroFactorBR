import HeavyFactorCore
import SwiftUI

/// Primeira abertura: oferece preencher pelo Apple Saúde e mostra o formulário do perfil.
struct OnboardingView: View {
    var body: some View {
        NavigationStack {
            ProfileForm(isOnboarding: true)
        }
    }
}

/// Formulário do perfil, usado na primeira abertura e em Perfil › Editar.
struct ProfileForm: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dismiss) private var dismiss
    var isOnboarding: Bool

    @State private var p = Profile()
    @State private var weight: Double?
    @State private var height: Double?
    @State private var bodyFat: Double?
    @State private var importing = false
    @State private var imported: String?

    var body: some View {
        Form {
            if isOnboarding {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HeavyFactor").font(.largeTitle.bold())
                        Text("Dieta para ganhar massa magra: metas de proteína, calorias que se ajustam ao seu peso e leitura de código de barras e tabela nutricional.")
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                }
            }

            if health.isAvailable {
                Section {
                    Button {
                        Task { await importFromHealth() }
                    } label: {
                        HStack {
                            Label("Preencher com o Apple Saúde", systemImage: "heart.fill")
                            Spacer()
                            if importing { ProgressView() }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.pink)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    Text(imported ?? "Lê peso, altura, % de gordura, sexo e data de nascimento, e liga a sincronização do peso.")
                        .foregroundStyle(health.lastError != nil && imported != nil ? .red : .secondary)
                }
            }

            Section {
                TextField("Nome (opcional)", text: $p.name)
                Picker("Sexo", selection: $p.sex) {
                    ForEach(Sex.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                DatePicker("Nascimento", selection: $p.birthDate, in: ...Date.now, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
                DecimalField(title: "Peso", value: $weight, unit: "kg")
                DecimalField(title: "Altura", value: $height, unit: "cm")
                DecimalField(title: "Gordura corporal (opcional)", value: $bodyFat, unit: "%")
            } header: {
                Text("Corpo")
            } footer: {
                if store.profile != nil && store.state.autoWeightFromLog {
                    Text("Mudar o peso registra a pesagem de hoje. O perfil mostra o peso de tendência, uma média que tira as oscilações de água e sal, por isso ele muda devagar.")
                }
            }

            Section("Rotina") {
                Picker("Atividade", selection: $p.activity) {
                    ForEach(ActivityLevel.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Objetivo", selection: $p.goal) {
                    ForEach(Goal.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("Tempo de treino", selection: $p.trainingLevel) {
                    ForEach(TrainingLevel.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Stepper("Refeições por dia: \(p.mealsPerDay)", value: $p.mealsPerDay, in: 2...7)
                Stepper("Proteína: \(formatNumber(p.proteinPerKg, digits: 1)) g/kg", value: $p.proteinPerKg, in: 1.6...3.0, step: 0.1)
            }

            if filled == nil {
                Section {
                    Label(missingHint, systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            if let preview {
                Section("Suas metas") {
                    Grid(horizontalSpacing: Layout.gap, verticalSpacing: 6) {
                        GridRow {
                            metric("kcal", preview.kcal, MacroColor.kcal)
                            metric("Proteína", preview.protein, MacroColor.protein)
                            metric("Carbo", preview.carbs, MacroColor.carbs)
                            metric("Gordura", preview.fat, MacroColor.fat)
                        }
                    }
                }
            }

            if isOnboarding {
                Section {
                    Button(action: save) {
                        Text("Começar").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(filled == nil)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    Text("O Apple Saúde é opcional: dá para ligar depois em Perfil › Integrações.")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(isOnboarding ? "Seu perfil" : "Editar perfil")
        .navigationBarTitleDisplayMode(isOnboarding ? .large : .inline)
        .toolbar {
            if !isOnboarding {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isOnboarding ? "Começar" : "Salvar", systemImage: "checkmark", action: save)
                    .disabled(filled == nil)
            }
        }
        .onAppear {
            if let existing = store.profile {
                p = existing
                weight = existing.weightKg
                height = existing.heightCm
                bodyFat = existing.bodyFatPct
            }
        }
    }

    /// Altura digitada em metros (1,80) vira centímetros.
    private var heightCm: Double? { height.map { $0 > 0 && $0 < 3 ? $0 * 100 : $0 } }

    private var missingHint: String {
        var parts: [String] = []
        if !(30...300).contains(weight ?? 0) { parts.append("o peso (kg)") }
        if !(120...230).contains(heightCm ?? 0) { parts.append("a altura (cm)") }
        return "Preencha \(parts.joined(separator: " e ")) para continuar. Não precisa do Apple Saúde."
    }

    /// Perfil completo e com valores plausíveis, ou nil.
    private var filled: Profile? {
        guard let w = weight, (30...300).contains(w), let h = heightCm, (120...230).contains(h) else { return nil }
        var out = p
        out.weightKg = w
        out.heightCm = h
        out.bodyFatPct = bodyFat.flatMap { (3...60).contains($0) ? $0 : nil }
        return out
    }

    private var preview: Targets? { filled.map { Coach.formulaTargets(profile: $0) } }

    private func metric(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.headline).monospacedDigit()
            Text(title).font(.caption2).foregroundStyle(color)
        }
        .fitting(1, scale: 0.6)
        .frame(maxWidth: .infinity)
    }

    private func save() {
        guard let profile = filled else { return }
        let weightChanged = store.profile?.weightKg != profile.weightKg
        store.saveProfile(profile)
        if weightChanged { store.logWeight(profile.weightKg, date: DayKey.today) }
        if !isOnboarding { dismiss() }
    }

    private func importFromHealth() async {
        importing = true
        defer { importing = false }
        imported = nil
        guard await health.requestAuthorization() else {
            imported = health.lastError ?? "Não foi possível abrir o Apple Saúde."
            return
        }
        let info = await health.readBodyInfo()
        if let d = info.birthDate { p.birthDate = d }
        if let s = info.sex { p.sex = s }
        if let w = info.weightKg { weight = w }
        if let h = info.heightCm { height = h }
        if let f = info.bodyFatPct { bodyFat = f }
        store.setHealthSync(true)
        health.startObserving(store)
        let got = [info.weightKg != nil ? "peso" : nil, info.heightCm != nil ? "altura" : nil,
                   info.bodyFatPct != nil ? "% de gordura" : nil, info.birthDate != nil ? "nascimento" : nil,
                   info.sex != nil ? "sexo" : nil].compactMap { $0 }
        imported = got.isEmpty
            ? "O Saúde não tem esses dados (ou o acesso foi negado em Ajustes › Saúde › Acesso a Dados). Preencha abaixo."
            : "Lido do Saúde: \(got.joined(separator: ", ")). Confira e complete o que faltar."
    }
}
