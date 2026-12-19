import HeavyFactorCore
import SwiftUI

/// Suplementação: checklist das doses de hoje, protocolo, adesão e proteína comida × pó.
/// Medicamentos só são registrados; o app nunca sugere dose.
struct SupplementsView: View {
    @Environment(AppStore.self) private var store
    @State private var editing: Supplement?
    @State private var showPresets = false
    var day: String = DayKey.today

    var body: some View {
        let list = store.activeSupplements
        let todays = list.filter { $0.scheduledDoses(on: day) > 0 }
        List {
            Section {
                summary(list)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section("Hoje") {
                if todays.isEmpty {
                    Text("Nada programado para hoje.").foregroundStyle(.secondary)
                }
                ForEach(todays) { s in doseRow(s) }
            }

            Section("Protocolo") {
                ForEach(list) { s in
                    Button { editing = s } label: {
                        HStack {
                            Label(s.name, systemImage: s.kind.symbol).fitting(2, scale: 0.85)
                            Spacer(minLength: 8)
                            Text("\(s.doseText) · \(s.timesPerDay)x/dia").font(.caption).foregroundStyle(.secondary).fitting()
                        }
                    }
                    .tint(.primary)
                    .swipeActions {
                        Button(role: .destructive) { store.deleteSupplement(s.id) } label: { Label("Remover", systemImage: "trash") }
                    }
                }
                Button("Adicionar da lista", systemImage: "list.bullet") { showPresets = true }
                Button("Cadastrar outro", systemImage: "plus") {
                    editing = Supplement(name: "", kind: .suplemento, dose: 1, unit: .g)
                }
            }

            let warnings = SupplementMath.warnings(food: store.totals(on: day),
                                                   supplements: SupplementMath.nutrients(store.state.supplements, taken: store.state.supplementLog[day]))
            if !warnings.isEmpty {
                Section("Atenção") {
                    ForEach(warnings, id: \.self) { w in
                        Label("\(w.key.label): \(formatAmount(w.total, unit: w.key.unit)) hoje, acima do limite seguro de \(formatAmount(w.limit, unit: w.key.unit)).",
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange).font(.subheadline)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Suplementação")
        .sheet(item: $editing) { s in NavigationStack { SupplementForm(supplement: s) } }
        .sheet(isPresented: $showPresets) { NavigationStack { SupplementPresetsView() } }
    }

    private func summary(_ list: [Supplement]) -> some View {
        let days = (0..<7).map { DayKey.adding(-$0, to: day) }
        let adherence = SupplementMath.adherence(store.state.supplements, log: store.state.supplementLog, days: days)
        let split = SupplementMath.proteinSplit(store.entries(on: day), foods: store.foodsById)
        let total = split.food + split.supplement
        return AdaptiveGrid(minColumnWidth: 140) {
            StatTile(title: "Adesão (7 dias)", value: adherence.map { "\(Int(($0 * 100).rounded()))%" } ?? "–",
                     detail: "doses marcadas / programadas", symbol: "checkmark.seal", color: .green)
            StatTile(title: "Proteína de pó", value: total > 0 ? "\(Int((split.supplement / total * 100).rounded()))%" : "–",
                     detail: "\(formatNumber(split.food)) g da comida, \(formatNumber(split.supplement)) g de suplemento",
                     symbol: "flask", color: MacroColor.protein)
        }
        .padding(.vertical, 4)
    }

    private func doseRow(_ s: Supplement) -> some View {
        let planned = s.scheduledDoses(on: day)
        let taken = store.state.supplementLog[day]?[s.id] ?? 0
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.name).fitting(2, scale: 0.85)
                Text([s.doseText, s.times?.joined(separator: ", ")].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(0..<planned, id: \.self) { i in
                    Button {
                        store.setTaken(s.id, doses: taken > i ? i : i + 1, on: day)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Image(systemName: taken > i ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(taken > i ? .green : .secondary)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct SupplementPresetsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(SupplementMath.presets) { p in
            let added = store.state.supplements[p.presetId].map { $0.archived != true } ?? false
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(p.name, systemImage: p.kind.symbol).font(.headline).fitting(2, scale: 0.8)
                    Spacer(minLength: 8)
                    Button(added ? "Adicionado" : "Adicionar") { store.saveSupplement(p.supplement) }
                        .buttonStyle(.glass)
                        .disabled(added)
                }
                Text(p.why).font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Suplementos comuns")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("OK", systemImage: "checkmark") { dismiss() } }
        }
    }
}

struct SupplementForm: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var supplement: Supplement

    private let weekdayNames = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]

    var body: some View {
        Form {
            Section {
                TextField("Nome", text: $supplement.name)
                Picker("Tipo", selection: $supplement.kind) {
                    ForEach(SupplementKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                DecimalField(title: "Dose", value: Binding(get: { supplement.dose }, set: { supplement.dose = $0 ?? 0 }),
                             unit: "")
                Picker("Unidade", selection: $supplement.unit) {
                    ForEach(DoseUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Stepper("\(supplement.timesPerDay)x por dia", value: $supplement.timesPerDay, in: 1...6)
            } footer: {
                if supplement.kind == .medicamento {
                    Text("Use a dose da sua receita. O app só registra, não recomenda doses de medicamentos.")
                }
            }
            Section("Dias (nenhum marcado = todos)") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(0..<7, id: \.self) { d in
                        let on = supplement.weekdays?.contains(d) ?? false
                        Button(weekdayNames[d]) {
                            var w = supplement.weekdays ?? []
                            if on { w.removeAll { $0 == d } } else { w.append(d) }
                            supplement.weekdays = w.isEmpty ? nil : w.sorted()
                        }
                        .font(.caption.weight(.semibold))
                        .fitting(1, scale: 0.6)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .buttonStyle(.plain)
                        .glassEffect(on ? .regular.tint(Color.accentColor.opacity(0.4)).interactive() : .regular.interactive(), in: .capsule)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Observação") {
                TextField("Ex.: tomar com o almoço", text: Binding($supplement.note, default: ""))
            }
        }
        .navigationTitle(supplement.name.isEmpty ? "Novo item" : supplement.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Salvar", systemImage: "checkmark") {
                    store.saveSupplement(supplement)
                    dismiss()
                }
                .disabled(supplement.name.trimmingCharacters(in: .whitespaces).isEmpty || supplement.dose <= 0)
            }
        }
    }
}
