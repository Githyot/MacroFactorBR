import HeavyFactorCore
import SwiftUI

/// Perfil: dados do corpo, conexão com o Apple Saúde e histórico de pesagens.
struct ProfileView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @State private var showWeight = false
    @State private var editing = false
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                if let p = store.profile {
                    Section("Você") {
                        LabeledContent("Peso", value: "\(formatNumber(p.weightKg, digits: 1)) kg")
                        LabeledContent("Altura", value: "\(formatNumber(p.heightCm)) cm")
                        LabeledContent("Idade", value: "\(TargetsMath.age(birthDate: p.birthDate)) anos")
                        if let bf = p.bodyFatPct { LabeledContent("Gordura corporal", value: "\(formatNumber(bf, digits: 1))%") }
                        LabeledContent("Atividade", value: p.activity.label)
                        Button("Editar perfil", systemImage: "pencil") { editing = true }
                    }
                }

                healthSection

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
            .sheet(isPresented: $showWeight) { WeightLogSheet() }
            .sheet(isPresented: $editing) {
                NavigationStack { ProfileForm(isOnboarding: false) }
            }
            .confirmationDialog("Apagar perfil, diário, alimentos e pesagens deste aparelho?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Apagar tudo", role: .destructive) { store.resetAll() }
            }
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
            } else {
                Text("O Apple Saúde não está disponível neste aparelho.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Integrações")
        } footer: {
            Text("Com o Saúde ligado, o app lê seu peso (inclusive de balanças inteligentes), grava as pesagens feitas aqui e recalcula calorias e macros sozinho. O peso do perfil segue o peso de tendência, que ignora oscilações de água e sal.")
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
