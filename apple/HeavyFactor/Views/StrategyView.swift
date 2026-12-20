import Charts
import HeavyFactorCore
import SwiftUI
import UniformTypeIdentifiers

private let ptBR = Locale(identifier: "pt_BR")

private func shortDate(_ key: String) -> String {
    DayKey.date(key).formatted(.dateTime.day().month(.abbreviated).locale(ptBR))
}

private func longDate(_ key: String) -> String {
    DayKey.date(key).formatted(.dateTime.day().month(.abbreviated).year().locale(ptBR))
}

private func signed(_ v: Double, digits: Int) -> String {
    "\(v > 0 ? "+" : v < 0 ? "−" : "")\(formatNumber(abs(v), digits: digits))"
}

/// Estratégia no estilo MacroFactor: contagem até o check-in, programa da semana, meta, gasto e históricos.
struct StrategyView: View {
    @Environment(AppStore.self) private var store
    @State private var sheet: StrategySheet?

    enum StrategySheet: String, Identifiable {
        case checkIn, goal, program
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let p = store.profile, let t = store.targets {
                    VStack(alignment: .leading, spacing: Layout.gap) {
                        header
                        programCard(t, p)
                        goalCard(p)
                        expenditureCard
                        bodyLink
                        shoppingLink
                        if !store.state.goalHistory.isEmpty { goalHistory }
                        if !store.state.checkIns.isEmpty { checkInHistory(p) }
                        explanation(p)
                    }
                    .padding(Layout.margin)
                }
            }
            .screenBackground()
            .navigationTitle("Estratégia")
            .toolbar { ToolbarItem(placement: .topBarLeading) { ModeMenu() } }
            .sheet(item: $sheet) { s in
                switch s {
                case .checkIn: CheckInView()
                case .goal: GoalEditor()
                case .program: ProgramEditor()
                }
            }
        }
    }

    // MARK: Contagem até o check-in

    private var header: some View {
        let due = store.checkInDue
        let days = store.daysUntilCheckIn
        return VStack(spacing: Layout.gap) {
            ZStack {
                Ring(progress: due ? 1 : days.map { Double(7 - $0) / 7 } ?? 0, color: MacroColor.carbs, lineWidth: 10)
                VStack(spacing: 2) {
                    if due {
                        Text("Check-in").font(.title.weight(.heavy))
                        Text("disponível hoje").font(.subheadline).foregroundStyle(.secondary)
                    } else if let days {
                        Text(days == 1 ? "1 DIA" : "\(days) DIAS").font(.title.weight(.heavy)).monospacedDigit()
                        Text("até o check-in").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text("Primeira semana").font(.title3.weight(.bold))
                        Text("registre peso e diário").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .fitting(1, scale: 0.6)
                .padding(28)
            }
            .frame(width: 190, height: 190)
            .frame(maxWidth: .infinity)

            HStack(spacing: 12) {
                Button { sheet = .goal } label: { Label("Meta", systemImage: "scope") }
                    .buttonStyle(.glass)
                Button { sheet = .checkIn } label: { Label("Check-in", systemImage: "calendar.badge.checkmark") }
                    .buttonStyle(.glassProminent)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: Programa da semana

    private func programCard(_ t: Targets, _ p: Profile) -> some View {
        let days = ["S", "T", "Q", "Q", "S", "S", "D"]
        let since = store.lastCheckIn.map { "\(shortDate($0.date)) – agora" } ?? "Até o primeiro check-in"
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Programa do coach").font(.title3.weight(.semibold))
                Text(since).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 4) {
                        Text("\(t.kcal)").font(.caption2.weight(.semibold)).monospacedDigit()
                            .padding(.horizontal, 4).padding(.vertical, 3)
                            .frame(maxWidth: .infinity)
                            .background(MacroColor.kcal.opacity(0.85), in: Capsule())
                            .foregroundStyle(.white)
                        block("\(t.protein) P", MacroColor.protein, height: 54)
                        block("\(t.fat) G", MacroColor.fat, height: 40)
                        block("\(t.carbs) C", MacroColor.carbs, height: 48)
                        Text(days[i]).font(.caption).foregroundStyle(.secondary)
                    }
                    .fitting(1, scale: 0.5)
                }
            }
            Text("\(p.macroProgram?.label ?? MacroProgram.balanced.label) · proteína \(formatNumber(p.proteinPerKg, digits: 1)) g/kg · check-in toda \(Coach.weekdayName(p.checkInWeekday ?? 2))")
                .font(.footnote).foregroundStyle(.secondary)
            Button { sheet = .program } label: { Label("Editar programa", systemImage: "pencil") }
                .buttonStyle(.glass)
        }
        .glassCard()
    }

    private func block(_ text: String, _ color: Color, height: CGFloat) -> some View {
        Text(text).font(.caption2.weight(.semibold)).monospacedDigit()
            .foregroundStyle(.black.opacity(0.8))
            .frame(maxWidth: .infinity, minHeight: height)
            .background(color, in: RoundedRectangle(cornerRadius: 6))
    }

    // MARK: Meta

    private func goalCard(_ p: Profile) -> some View {
        let weight = store.trendWeight ?? p.weightKg
        let r = Coach.rate(p, weightKg: weight)
        let title: String = switch p.goal {
        case .cut: "Meta de perda de peso"
        case .bulk: "Meta de ganho de massa"
        case .recomp: "Manutenção / recomposição"
        }
        let since = store.state.goalHistory.last.map { "\(shortDate($0.start)) – agora" } ?? p.goal.label
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.weight(.semibold))
                Text(since).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline) {
                stat(p.goalWeightKg.map { formatNumber($0, digits: 1) } ?? "–", unit: "kg", label: "Peso alvo")
                Spacer(minLength: 8)
                stat(signed(r.pct / 100 * weight, digits: 2), unit: "kg", label: "Por semana")
                Spacer(minLength: 8)
                stat(signed(r.pct, digits: 2), unit: "%", label: "Do peso/semana")
            }
            if r.goalReached {
                Label("Peso alvo alcançado: calorias de manutenção.", systemImage: "checkmark.seal")
                    .font(.footnote).foregroundStyle(MacroColor.carbs)
            }
            Button { sheet = .goal } label: { Label("Editar meta", systemImage: "pencil") }
                .buttonStyle(.glass)
        }
        .glassCard()
    }

    private func stat(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.title2.weight(.semibold)).monospacedDigit()
                Text(unit).font(.subheadline).foregroundStyle(.secondary)
            }
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .fitting(1, scale: 0.6)
    }

    // MARK: Gasto

    private var expenditureCard: some View {
        let e = store.expenditure
        let series = (e?.series ?? []).suffix(90)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Gasto diário", trailing: e.map { "\(formatNumber(Double($0.tdee))) kcal" })
            if let e {
                Text(expenditureStatus(e)).font(.subheadline).foregroundStyle(.secondary)
                if series.count >= 2 {
                    Chart(Array(series), id: \.date) { pt in
                        LineMark(x: .value("Dia", DayKey.date(pt.date)), y: .value("kcal", pt.kcal))
                            .foregroundStyle(MacroColor.kcal)
                            .interpolationMethod(.monotone)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 140)
                }
            }
            Toggle(isOn: Binding(get: { store.state.expenditureDynamic }, set: { v in store.update { $0.expenditureDynamic = v } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gasto dinâmico")
                    Text("Aprende com o diário e o peso. Desligado, usa só a fórmula.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .glassCard()
    }

    private func expenditureStatus(_ e: ExpenditureEstimate) -> String {
        if !store.state.expenditureDynamic { return "Pela fórmula (taxa basal × atividade)." }
        if e.isCalibrated {
            return "Calibrado pelos seus dados: \(e.loggedDays) dias de diário e \(e.weighIns) pesagens nas últimas 3 semanas. Começou em \(formatNumber(Double(e.formulaTdee))) kcal pela fórmula."
        }
        if e.isAdaptive {
            let left = max(0, 14 - e.updatedDays)
            return "Calibrando: \(e.updatedDays) de 14 dias de ajuste. Faltam \(left) \(left == 1 ? "dia" : "dias") registrando o diário completo para ficar preciso."
        }
        let missing = e.missingToStart
        if missing.isEmpty { return "Ainda pela fórmula: o ajuste começa amanhã." }
        return "Ainda pela fórmula. Para o gasto começar a aprender com você, faltam " + (missing.count > 1 ? missing.dropLast().joined(separator: ", ") + " e " + missing.last! : missing[0]) + ". Dia completo = pelo menos 800 kcal registradas."
    }

    private var bodyLink: some View {
        NavigationLink { BodyDataView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "figure.arms.open").font(.title2).foregroundStyle(MacroColor.weight).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gordura, medidas e exportação").font(.headline)
                    let bf = store.bodyFatNow
                    Text(bf.pct.map { "Gordura agora: \(formatNumber($0, digits: 1))%" } ?? "Registre sua % de gordura e medidas")
                        .font(.subheadline).foregroundStyle(.secondary).fitting(2, scale: 0.8)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .glassCard()
        }
        .buttonStyle(.plain)
    }

    private var shoppingLink: some View {
        NavigationLink { ShoppingListView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "cart").font(.title2).foregroundStyle(MacroColor.carbs).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lista de compras").font(.headline)
                    let items = Array((store.state.shoppingList?.items ?? [:]).values)
                    Text(items.isEmpty ? "Pratos da semana em peso cru, com preços" : "\(items.filter(\.checked).count) de \(items.count) itens comprados")
                        .font(.subheadline).foregroundStyle(.secondary).fitting(2, scale: 0.8)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .glassCard()
        }
        .buttonStyle(.plain)
    }

    // MARK: Históricos

    private var goalHistory: some View {
        let periods = store.state.goalHistory.sorted { $0.start > $1.start }
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Histórico de metas")
            ForEach(Array(periods.enumerated()), id: \.element.id) { i, g in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(longDate(g.start)) – \(i == 0 ? "agora" : longDate(periods[i - 1].start))")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("\(formatNumber(g.startWeightKg, digits: 1)) kg").font(.title3.weight(.semibold))
                    }
                    Spacer(minLength: 8)
                    Text(g.goal == .cut ? "Perda" : g.goal == .bulk ? "Ganho" : "Manutenção").foregroundStyle(.secondary)
                    if i == 0 { Image(systemName: "hourglass").foregroundStyle(.secondary) }
                }
                if i < periods.count - 1 { Divider() }
            }
        }
        .glassCard()
    }

    private func checkInHistory(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Check-ins")
            ForEach(store.sortedCheckIns.prefix(12)) { c in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(longDate(c.date)).font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Text("\(c.kcal) kcal").monospacedDigit().foregroundStyle(MacroColor.kcal)
                    }
                    Text("\(formatNumber(c.trendWeightKg, digits: 1)) kg\(c.bodyFatPct.map { " · \(formatNumber($0, digits: 1))% gordura" } ?? "") · gasto \(c.tdee) · P \(c.protein) G \(c.fat) C \(c.carbs)")
                        .font(.caption).foregroundStyle(.secondary).fitting(2, scale: 0.8)
                }
                .contextMenu {
                    Button("Apagar check-in", systemImage: "trash", role: .destructive) { store.deleteCheckIn(c.date) }
                }
            }
        }
        .glassCard()
    }

    private func explanation(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "De onde vêm os números")
            let lines = (store.lastCheckIn ?? store.previewCheckIn()).map { Coach.explain($0, sex: p.sex) } ?? []
            ForEach(lines, id: \.self) { line in
                Label { Text(line).font(.subheadline) } icon: { Image(systemName: "checkmark.circle").foregroundStyle(.secondary) }
            }
        }
        .glassCard()
    }
}

// MARK: - Check-in

/// Check-in semanal: mostra o que mudou (peso, gordura, gasto) e as metas novas antes de aplicar.
struct CheckInView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var bodyFat: Double?

    var body: some View {
        NavigationStack {
            Form {
                if let c = store.previewCheckIn(extraBodyFat: bodyFat.flatMap { (3...60).contains($0) ? $0 : nil }) {
                    Section("Corpo") {
                        LabeledContent("Peso de tendência", value: "\(formatNumber(c.trendWeightKg, digits: 1)) kg")
                        LabeledContent("Mudança por semana", value: "\(signed(c.weeklyChangeKg * 1000, digits: 0)) g")
                        if let bf = c.bodyFatPct {
                            LabeledContent("Gordura corporal", value: "\(formatNumber(bf, digits: 1))%")
                            if let lean = c.leanMassKg { LabeledContent("Massa magra", value: "\(formatNumber(lean, digits: 1)) kg") }
                        }
                        DecimalField(title: "Gordura medida hoje (opcional)", value: $bodyFat, unit: "%")
                    }
                    Section("Energia") {
                        LabeledContent("Gasto diário", value: "\(c.tdee) kcal")
                        if let avg = c.avgIntake { LabeledContent("Você comeu em média", value: "\(avg) kcal") }
                        LabeledContent("Ritmo", value: c.goalReached ? "Manutenção" : "\(signed(c.weeklyRatePct, digits: 2))% do peso/semana")
                    }
                    Section("Metas da semana") {
                        LabeledContent("Calorias") {
                            HStack(spacing: 6) {
                                if let prev = c.previousKcal, prev != c.kcal {
                                    Text("\(prev)").strikethrough().foregroundStyle(.secondary)
                                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                                }
                                Text("\(c.kcal) kcal").bold().foregroundStyle(MacroColor.kcal)
                            }
                            .monospacedDigit()
                        }
                        LabeledContent("Proteína", value: "\(c.protein) g")
                        LabeledContent("Gordura", value: "\(c.fat) g")
                        LabeledContent("Carboidrato", value: "\(c.carbs) g")
                        LabeledContent("Fibra", value: "\(formatNumber(FiberGoal.grams(kcal: Double(c.kcal)))) g")
                    }
                    Section("Por quê") {
                        ForEach(Coach.explain(c, sex: store.profile?.sex ?? .male), id: \.self) { Text($0).font(.subheadline) }
                    }
                } else {
                    Text("Configure o perfil primeiro.")
                }
            }
            .navigationTitle("Check-in semanal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aplicar", systemImage: "checkmark") {
                        let bf = bodyFat.flatMap { (3...60).contains($0) ? $0 : nil }
                        if let c = store.previewCheckIn(extraBodyFat: bf) { store.applyCheckIn(c, bodyFatMeasured: bf) }
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Editar meta

struct GoalEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Profile()
    @State private var goalWeight: Double?
    @State private var customRate = false
    @State private var rate = 0.5
    @State private var loaded = false

    private var weight: Double { store.trendWeight ?? draft.weightKg }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Objetivo", selection: $draft.goal) {
                        ForEach(Goal.allCases, id: \.self) { Text($0 == .bulk ? "Ganhar" : $0 == .cut ? "Perder" : "Manter").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(draft.goal.description).font(.footnote).foregroundStyle(.secondary)
                    if draft.goal == .bulk {
                        Picker("Nível de treino", selection: $draft.trainingLevel) {
                            ForEach(TrainingLevel.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                    }
                }
                if draft.goal != .recomp {
                    Section {
                        DecimalField(title: "Peso alvo (opcional)", value: $goalWeight, unit: "kg")
                    } footer: {
                        Text(goalWeightNote)
                    }
                    Section {
                        Toggle("Escolher o ritmo", isOn: $customRate)
                        if customRate {
                            let range = Coach.rateRange(draft.goal)
                            VStack(alignment: .leading) {
                                Text("\(formatNumber(rate, digits: 2))% do peso por semana (\(formatNumber(rate / 100 * weight * 1000)) g)")
                                    .monospacedDigit()
                                Slider(value: $rate, in: range, step: 0.05)
                            }
                        } else {
                            LabeledContent("Recomendado", value: "\(formatNumber(Coach.recommendedRatePct(draft), digits: 2))% por semana")
                        }
                    } header: {
                        Text("Ritmo")
                    } footer: {
                        Text(draft.goal == .bulk
                             ? "Ganho lento favorece massa magra. Acima de 0,5% por semana o excesso tende a virar gordura."
                             : "Até ~1% por semana preserva massa magra com proteína alta e treino.")
                    }
                }
            }
            .navigationTitle("Meta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") {
                        var p = draft
                        p.goalWeightKg = draft.goal == .recomp ? nil : goalWeight.flatMap { (30...300).contains($0) ? $0 : nil }
                        p.weeklyRatePct = customRate && draft.goal != .recomp ? rate : nil
                        store.saveProfile(p)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded, let p = store.profile else { return }
                loaded = true
                draft = p
                goalWeight = p.goalWeightKg
                customRate = p.weeklyRatePct != nil
                rate = p.weeklyRatePct ?? max(Coach.recommendedRatePct(p), 0.1)
            }
            .onChange(of: draft.goal) { _, g in
                let r = Coach.rateRange(g)
                if g != .recomp { rate = min(max(rate, r.lowerBound), r.upperBound) }
            }
        }
    }

    private var goalWeightNote: String {
        guard let gw = goalWeight else { return "Sem peso alvo, o ritmo vale até você mudar a meta." }
        if (draft.goal == .bulk && gw <= weight) || (draft.goal == .cut && gw >= weight) {
            return "Com \(formatNumber(weight, digits: 1)) kg de tendência esse alvo já foi alcançado: as calorias ficam em manutenção."
        }
        let r = Coach.rate(draft, weightKg: weight).pct
        let perWeek = abs(customRate ? rate : (r == 0 ? Coach.recommendedRatePct(draft) : abs(r))) / 100 * weight
        guard perWeek > 0 else { return "" }
        let weeks = Int((abs(gw - weight) / perWeek).rounded(.up))
        return "Faltam \(formatNumber(abs(gw - weight), digits: 1)) kg: cerca de \(weeks) semanas nesse ritmo. Ao chegar, o plano vira manutenção."
    }
}

// MARK: - Editar programa

struct ProgramEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = Profile()
    @State private var program = MacroProgram.balanced
    @State private var weekday = 2
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Divisão dos macros") {
                    Picker("Programa", selection: $program) {
                        ForEach(MacroProgram.allCases, id: \.self) { m in
                            VStack(alignment: .leading) {
                                Text(m.label)
                                Text(m.description).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(m)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    Stepper("Proteína: \(formatNumber(draft.proteinPerKg, digits: 1)) g/kg", value: $draft.proteinPerKg, in: 1.6...3.0, step: 0.1)
                        .monospacedDigit()
                    Stepper("Refeições por dia: \(draft.mealsPerDay)", value: $draft.mealsPerDay, in: 2...8)
                } footer: {
                    Text("A proteína vem primeiro; a gordura nunca fica abaixo de 0,6 g/kg; o carboidrato recebe o resto. Com gordura corporal alta, a proteína é calculada pela massa magra.")
                }
                Section {
                    Toggle("Ciclo de carboidrato (mais nos dias de treino)", isOn: $draft.carbCycling)
                    if draft.carbCycling {
                        Stepper("Treinos por semana: \(draft.trainingDays)", value: $draft.trainingDays, in: 1...6)
                    }
                }
                Section {
                    Picker("Dia do check-in", selection: $weekday) {
                        ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { Text(Coach.weekdayName($0).capitalized).tag($0) }
                    }
                } footer: {
                    Text("Toda semana, nesse dia, o app revisa peso, gordura e gasto e propõe as metas novas.")
                }
            }
            .navigationTitle("Programa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") {
                        var p = draft
                        p.macroProgram = program
                        p.checkInWeekday = weekday
                        store.saveProfile(p)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded, let p = store.profile else { return }
                loaded = true
                draft = p
                program = p.macroProgram ?? .balanced
                weekday = p.checkInWeekday ?? 2
            }
        }
    }
}

// MARK: - Gordura, medidas e exportação

struct BodyDataView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @State private var newFat: Double?
    @State private var fatDate = Date.now
    @State private var editingMeasurement: BodyMeasurement?
    @State private var exporting = false
    @State private var exportURL: URL?

    var body: some View {
        Form {
            Section {
                let now = store.bodyFatNow
                LabeledContent("Agora", value: now.pct.map { "\(formatNumber($0, digits: 1))%" } ?? "–")
                DecimalField(title: "Nova medição", value: $newFat, unit: "%")
                DatePicker("Dia", selection: $fatDate, in: ...Date.now, displayedComponents: .date)
                    .environment(\.locale, ptBR)
                Button("Registrar gordura", systemImage: "plus") {
                    if let v = newFat, (3...60).contains(v) {
                        store.logBodyFat(v, date: DayKey.from(fatDate))
                        newFat = nil
                    }
                }
                .disabled(!(3...60).contains(newFat ?? 0))
                ForEach(store.state.bodyFatLog.reversed()) { r in
                    HStack {
                        Text(longDate(r.date))
                        if r.source == .health {
                            Image(systemName: "heart.fill").foregroundStyle(.pink).font(.caption).accessibilityLabel("Do Apple Saúde")
                        }
                        Spacer(minLength: 8)
                        Text("\(formatNumber(r.pct, digits: 1))%").monospacedDigit()
                    }
                    .swipeActions {
                        Button(role: .destructive) { store.removeBodyFat(r.date) } label: { Label("Apagar", systemImage: "trash") }
                    }
                }
            } header: {
                Text("Gordura corporal")
            } footer: {
                Text("Com o Apple Saúde ligado, as medições da balança entram sozinhas. O check-in usa a mediana das últimas 2 semanas (bioimpedância oscila muito) e, sem medição recente, projeta a última pela mudança de peso.")
            }

            Section("Medidas (cm)") {
                Button("Nova medição", systemImage: "ruler") { editingMeasurement = BodyMeasurement(date: DayKey.today) }
                ForEach(store.state.measurements.reversed()) { m in
                    Button { editingMeasurement = m } label: {
                        HStack {
                            Text(longDate(m.date))
                            Spacer(minLength: 8)
                            Text(m.cm[.waist].map { "cintura \(formatNumber($0, digits: 1))" } ?? "\(m.cm.count) medidas")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { store.removeMeasurement(m.date) } label: { Label("Apagar", systemImage: "trash") }
                    }
                }
            }

            Section {
                NavigationLink { MacroFactorImportView() } label: { Label("Importar do MacroFactor", systemImage: "tablecells") }
                Button {
                    Task { await export() }
                } label: {
                    HStack {
                        Label("Gerar planilha (.xlsx)", systemImage: "tablecells")
                        if exporting { Spacer(); ProgressView() }
                    }
                }
                .disabled(exporting)
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Compartilhar \(exportURL.lastPathComponent)", systemImage: "square.and.arrow.up") }
                }
            } header: {
                Text("Importar e exportar")
            } footer: {
                Text("Mesmas abas da exportação do MacroFactor: calorias e macros, micronutrientes, peso na balança, medidas, peso de tendência, gasto e passos, mais os check-ins. Abre no Numbers, Excel e Google Planilhas.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Corpo e dados")
        .sheet(item: $editingMeasurement) { m in MeasurementEditor(measurement: m) }
    }

    private func export() async {
        exporting = true
        defer { exporting = false }
        let fromHealth = store.state.healthSync ? await health.readSteps() : [:]
        let steps = store.state.stepsLog.merging(fromHealth) { _, h in h }
        let data = store.exportSpreadsheet(steps: steps)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("HeavyFactor-\(DayKey.today.replacingOccurrences(of: "-", with: "")).xlsx")
        do {
            try data.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            exportURL = nil
        }
    }
}

struct MeasurementEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var measurement: BodyMeasurement
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Dia", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .environment(\.locale, ptBR)
                ForEach(BodyMeasurement.Site.allCases, id: \.self) { site in
                    DecimalField(title: site.label,
                                 value: Binding(get: { measurement.cm[site] }, set: { measurement.cm[site] = $0 }),
                                 unit: "cm")
                }
            }
            .navigationTitle("Medidas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") {
                        var m = measurement
                        let newDate = DayKey.from(date)
                        if newDate != m.date { store.removeMeasurement(m.date) }
                        m.date = newDate
                        m.cm = m.cm.filter { (5...300).contains($0.value) }
                        store.saveMeasurement(m)
                        dismiss()
                    }
                }
            }
            .onAppear { date = DayKey.date(measurement.date) }
        }
    }
}

// MARK: - Importar do MacroFactor

/// Lê a planilha exportada pelo MacroFactor (ou pelo próprio HeavyFactor) e junta ao histórico.
struct MacroFactorImportView: View {
    @Environment(AppStore.self) private var store
    @State private var picking = false
    @State private var working = false
    @State private var report: [String] = []
    @State private var error: String?
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section {
                Label("No MacroFactor: More › Data Management › Data Export. A Granular Export traz a planilha (.xlsx) e o registro de alimentos (.csv): salve os dois no app Arquivos e escolha os dois de uma vez.",
                      systemImage: "square.and.arrow.down")
                    .font(.subheadline)
                Button {
                    picking = true
                } label: {
                    HStack {
                        Label("Escolher os arquivos (.xlsx e .csv)", systemImage: "tablecells.badge.ellipsis")
                        Spacer()
                        if working { ProgressView() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .disabled(working)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text("A planilha traz calorias e macros por dia, micronutrientes, pesagens com % de gordura, medidas e o gasto calculado pelo MacroFactor, que vira o ponto de partida do gasto daqui. O .csv traz cada alimento registrado, que entra no Diário (a refeição sai do horário) e em Meus alimentos. Nada que já está no app é apagado: dias com diário ou pesagem aqui ficam como estão. Pode importar de novo sem duplicar.")
            }

            if !report.isEmpty {
                Section {
                    ForEach(report, id: \.self) { Label($0, systemImage: "checkmark.circle").font(.subheadline) }
                } header: {
                    Text("Importado")
                } footer: {
                    Text("Veja os dias abaixo, no Diário (voltando até as datas), no gráfico de peso do Painel e no gasto da Estratégia.")
                }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }
            if !store.state.importedIntake.isEmpty || !store.state.importedExpenditure.isEmpty || store.macroFactorEntryCount > 0 {
                Section {
                    NavigationLink { ImportedDaysView() } label: {
                        LabeledContent("Dias de calorias e macros", value: "\(store.state.importedIntake.count)")
                    }
                    NavigationLink { ProfileWeightsList() } label: {
                        LabeledContent("Pesagens no app", value: "\(store.state.weights.count)")
                    }
                    NavigationLink { BodyDataView() } label: {
                        LabeledContent("Gordura e medidas", value: "\(store.state.bodyFatLog.count + store.state.measurements.count)")
                    }
                    LabeledContent("Alimentos registrados", value: "\(store.macroFactorEntryCount)")
                    LabeledContent("Dias de gasto", value: "\(store.state.importedExpenditure.count)")
                    Button("Remover calorias, alimentos e gasto importados", role: .destructive) { confirmClear = true }
                } header: {
                    Text("Onde ver")
                } footer: {
                    Text("Pesagens, gordura e medidas importadas ficam no histórico e podem ser apagadas uma a uma.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Importar do MacroFactor")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.spreadsheet, .commaSeparatedText, .data], allowsMultipleSelection: true) { result in
            guard case let .success(urls) = result, !urls.isEmpty else { return }
            Task { await importFiles(urls) }
        }
        .confirmationDialog("Remover as calorias, os alimentos registrados e o gasto vindos do MacroFactor?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Remover", role: .destructive) { store.clearMacroFactorImport() }
        }
    }

    private enum Parsed: Sendable {
        case sheet(MacroFactorImport.Result)
        case foods(MacroFactorImport.FoodLog)
    }

    private func importFiles(_ urls: [URL]) async {
        working = true
        defer { working = false }
        error = nil
        let parsed: [Parsed]
        do {
            parsed = try await Task.detached(priority: .userInitiated) { () throws -> [Parsed] in
                try urls.map { url in
                    let ok = url.startAccessingSecurityScopedResource()
                    defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    if data.starts(with: [0x50, 0x4B]) { return .sheet(try MacroFactorImport.parse(data)) }
                    let text = String(decoding: data, as: UTF8.self)
                    guard MacroFactorImport.isFoodLogCSV(text) else { throw XLSXReadError.corrupt("formato") }
                    return .foods(MacroFactorImport.foodLog(from: text))
                }
            }.value
        } catch {
            self.error = "Não reconheci um dos arquivos: use a planilha .xlsx ou o .csv de alimentos da exportação do MacroFactor."
            return
        }
        var lines: [String] = []
        // A planilha primeiro e os alimentos depois: dias com alimentos passam a mostrar os alimentos.
        for case let .sheet(r) in parsed where !r.isEmpty {
            let sum = store.importMacroFactor(r)
            if sum.days > 0 { lines.append("\(sum.days) dias de calorias, macros e micros") }
            if sum.weights > 0 { lines.append("\(sum.weights) pesagens") }
            if sum.bodyFat > 0 { lines.append("\(sum.bodyFat) medições de % de gordura") }
            if sum.measurements > 0 { lines.append("\(sum.measurements) dias de medidas") }
            if sum.expenditureDays > 0 {
                lines.append("Gasto de \(sum.expenditureDays) dias\(sum.lastExpenditure.map { ", último \(formatNumber(Double($0))) kcal" } ?? "")")
            }
        }
        for case let .foods(log) in parsed where !log.entries.isEmpty {
            let sum = store.importMacroFactorFoods(log)
            if sum.entries > 0 { lines.append("\(sum.entries) alimentos registrados em \(sum.days) dias, no Diário") }
            if sum.newFoods > 0 { lines.append("\(sum.newFoods) alimentos novos em Meus alimentos") }
            if sum.skippedDays > 0 { lines.append("\(sum.skippedDays) dias ficaram como estavam, porque já tinham registros seus") }
        }
        let anyData = parsed.contains { p in
            switch p {
            case let .sheet(r): return !r.isEmpty
            case let .foods(l): return !l.entries.isEmpty
            }
        }
        guard anyData else {
            error = "Não encontrei dados do MacroFactor nesses arquivos."
            return
        }
        report = lines.isEmpty ? ["Nada novo para importar."] : lines + ["Faça um check-in na Estratégia para recalcular as metas com esse histórico."]
    }
}

// MARK: - Dias importados

private func nutrientText(_ key: NutrientKey, _ v: Double) -> String {
    "\(formatNumber(v, digits: v < 10 ? 1 : 0)) \(key.unit)"
}

/// Dia que veio da planilha do MacroFactor: só os totais (os alimentos vêm do .csv).
struct ImportedDaySection: View {
    var totals: Nutrients

    var body: some View {
        Section {
            HStack {
                Text("\(formatNumber(totals[.kcal] ?? 0)) kcal").font(.headline).monospacedDigit()
                Spacer(minLength: 8)
                Text("P \(formatNumber(totals[.protein] ?? 0))  C \(formatNumber(totals[.carbs] ?? 0))  G \(formatNumber(totals[.fat] ?? 0))")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            let micros = NutrientKey.allCases.filter { ![.kcal, .protein, .carbs, .fat].contains($0) && totals[$0] != nil }
            if !micros.isEmpty {
                DisclosureGroup("Micronutrientes (\(micros.count))") {
                    ForEach(micros, id: \.self) { k in
                        LabeledContent(k.label, value: nutrientText(k, totals[k] ?? 0)).font(.subheadline)
                    }
                }
            }
        } header: {
            Label("Importado do MacroFactor", systemImage: "tablecells").font(.subheadline.weight(.semibold))
        } footer: {
            Text("Só os totais do dia vieram da planilha. Para ver os alimentos, importe também o .csv da Granular Export em Perfil › Importar do MacroFactor. Se você registrar alimentos aqui nesse dia, eles passam a valer no lugar.")
        }
    }
}

/// Lista dos dias importados, do mais recente para o mais antigo.
struct ImportedDaysView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let days = store.state.importedIntake.keys.sorted(by: >)
        List {
            Section {
                ForEach(days, id: \.self) { d in
                    let n = store.state.importedIntake[d] ?? [:]
                    NavigationLink {
                        List { ImportedDaySection(totals: n) }
                            .scrollContentBackground(.hidden)
                            .screenBackground()
                            .navigationTitle(longDate(d))
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(longDate(d))
                                Text("P \(formatNumber(n[.protein] ?? 0))  C \(formatNumber(n[.carbs] ?? 0))  G \(formatNumber(n[.fat] ?? 0))")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer(minLength: 8)
                            Text("\(formatNumber(n[.kcal] ?? 0)) kcal").monospacedDigit()
                        }
                    }
                }
            } footer: {
                Text("Esses dias também aparecem no Diário (volte até a data) e entram no cálculo do gasto.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Dias importados")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Pesagens guardadas no app (inclui as importadas), com a origem de cada uma.
struct ProfileWeightsList: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        List {
            ForEach(store.sortedWeights.reversed()) { w in
                HStack {
                    Text(longDate(w.date))
                    if w.source == .health {
                        Image(systemName: "heart.fill").foregroundStyle(.pink).font(.caption).accessibilityLabel("Do Apple Saúde")
                    }
                    Spacer(minLength: 8)
                    if let bf = store.state.bodyFatLog.first(where: { $0.date == w.date }) {
                        Text("\(formatNumber(bf.pct, digits: 1))%").foregroundStyle(.secondary).monospacedDigit()
                    }
                    Text("\(formatNumber(w.kg, digits: 1)) kg").monospacedDigit()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Pesagens")
        .navigationBarTitleDisplayMode(.inline)
    }
}
