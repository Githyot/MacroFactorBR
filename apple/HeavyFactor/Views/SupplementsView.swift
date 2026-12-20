import HeavyFactorCore
import SwiftUI
import UserNotifications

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

            ProteinTopUpSettingsSection()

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

// MARK: - Whey de reserva (fim do dia)

/// Aviso no Diário: a comida não bateu a meta de proteína → dose de whey sugerida, registrada em um toque.
struct ProteinTopUpCard: View {
    @Environment(AppStore.self) private var store
    let date: String
    let r: ProteinTopUp.Result
    let whey: Food?

    var body: some View { content(r, whey) }

    @ViewBuilder
    private func content(_ r: ProteinTopUp.Result, _ whey: Food?) -> some View {
        let kcalGoal = store.dayTargets(on: date)?.kcal ?? 0
        VStack(alignment: .leading, spacing: 8) {
            Label("Faltam \(formatNumber(r.gap, digits: 1)) g de proteína", systemImage: "flask.fill")
                .font(.headline)
                .foregroundStyle(MacroColor.protein)
            if let whey, r.hasDose {
                if r.status == .farBelow {
                    Text("O dia ficou muito abaixo da meta. O whey cobre no máximo \(formatNumber(r.protein, digits: 1)) g; ainda faltariam \(formatNumber(r.remainingGap, digits: 1)) g. Vale uma refeição com comida de verdade.")
                        .font(.footnote).foregroundStyle(.orange)
                }
                Text("\(r.status == .farBelow ? "Dose máxima" : "Sugestão"): **\(r.label)** de \(whey.name)\(whey.brand.map { " (\($0))" } ?? "")")
                    .font(.subheadline)
                Text("+\(formatNumber(r.protein, digits: 1)) g de proteína, +\(r.kcal) kcal · calorias do dia ficam em \(r.kcalAfter) de \(kcalGoal)")
                    .font(.caption).foregroundStyle(.secondary)
                if r.overKcal {
                    Label("Com a dose você passa \(r.kcalAfter - kcalGoal) kcal da meta. A decisão é sua.", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
                HStack {
                    Button("Registrar dose", systemImage: "plus.circle.fill") {
                        store.logProteinTopUp(food: whey, grams: r.grams, label: r.label, on: date)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    .buttonStyle(.glassProminent)
                    Button("Hoje não") { store.dismissProteinTopUp(on: date) }
                        .buttonStyle(.glass)
                }
                .padding(.top, 2)
            } else {
                Text("Cadastre o seu whey (pelo rótulo ou código de barras) para o app sugerir a dose que fecha o dia.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Hoje não") { store.dismissProteinTopUp(on: date) }
                    .buttonStyle(.glass)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
        .padding(.vertical, 4)
    }
}

/// Configurações do whey de reserva: ligar/desligar, horário, qual whey e o limite mínimo.
struct ProteinTopUpSettingsSection: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let s = store.state.proteinTopUp
        Section {
            Toggle("Sugerir whey no fim do dia", isOn: Binding(
                get: { s.enabled },
                set: { on in
                    store.updateProteinTopUp { $0.enabled = on }
                    if on { ProteinTopUpReminder.requestPermission() }
                }))
            if s.enabled {
                DatePicker("Horário da checagem", selection: Binding(
                    get: { Self.date(from: s.checkTime) },
                    set: { d in store.updateProteinTopUp { $0.checkTime = Self.time(from: d) } }),
                    displayedComponents: .hourAndMinute)
                Stepper(value: Binding(get: { s.minGapG }, set: { v in store.updateProteinTopUp { $0.minGapG = v } }), in: 0...50, step: 5) {
                    HStack {
                        Text("Sugerir se faltar mais de")
                        Spacer()
                        Text("\(formatNumber(s.minGapG)) g").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                let options = store.wheyOptions
                if options.isEmpty {
                    Text("Cadastre o seu whey pelo rótulo ou código de barras para ele aparecer aqui.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    let chosen = ProteinTopUp.pickWhey(s, foods: store.foodsById, customIds: Set(store.state.customFoods.keys))
                    Picker("Whey", selection: Binding(
                        get: { chosen?.id ?? "" },
                        set: { id in store.updateProteinTopUp { $0.foodId = id } })) {
                        ForEach(options.prefix(12)) { f in
                            Text("\(f.name)\(f.brand.map { " (\($0))" } ?? "") · \(formatNumber(f.per100g[.protein] ?? 0)) g/100 g").tag(f.id)
                        }
                    }
                }
            }
        } header: {
            Text("Whey de reserva")
        } footer: {
            Text("O whey fica fora dos pratos salvos. No horário, ou quando você registra o jantar ou a ceia, o Diário compara a proteína com a meta e sugere a dose que falta (meia dose = 15 g, até 2 doses).")
        }
    }

    static func date(from time: String) -> Date {
        let m = ProteinTopUp.minutes(of: time) ?? 20 * 60
        return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now) ?? .now
    }

    static func time(from date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 20, c.minute ?? 0)
    }
}

/// Notificação no horário da checagem quando a proteína do dia ainda não bateu a meta.
/// É refeita a cada alteração dos dados, então o texto acompanha o que foi registrado.
@MainActor
enum ProteinTopUpReminder {
    static let id = "protein-top-up"

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func reschedule(_ store: AppStore) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let s = store.state.proteinTopUp
        let today = DayKey.today
        let cal = Calendar.current
        guard s.enabled, !s.dismissed.contains(today), let m = ProteinTopUp.minutes(of: s.checkTime),
              let fire = cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now), fire > .now,
              let top = store.proteinTopUpNow(on: today), top.result.status != .met, top.result.status != .small else { return }
        let r = top.result, whey = top.whey
        let title = "Faltam \(formatNumber(r.gap, digits: 1)) g de proteína"
        let body: String
        if let whey, r.hasDose {
            body = r.status == .farBelow
                ? "O dia ficou muito abaixo da meta: o whey cobre só \(formatNumber(r.protein, digits: 1)) g. Vale uma refeição."
                : "Sugestão: \(r.label) de \(whey.name) (+\(formatNumber(r.protein, digits: 1)) g de proteína, +\(r.kcal) kcal)."
        } else {
            body = "Abra o Diário para ver o que falta."
        }
        let when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let requestId = id
        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: requestId, content: content, trigger: trigger))
        }
    }
}
