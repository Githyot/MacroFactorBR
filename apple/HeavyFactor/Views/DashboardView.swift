import Charts
import HeavyFactorCore
import SwiftUI

/// Painel: anel de calorias, grade de macros, peso de tendência e Apple Saúde.
struct DashboardView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    var openDiary: () -> Void
    @State private var showWeight = false
    @State private var showCheckIn = false
    @State private var showStepsHelp = false
    @AppStorage("sugarLimitPct") private var sugarLimitPct = 10
    /// 0 = automático pela meta e idade (StepGoal).
    @AppStorage("stepGoal") private var stepGoal = 0
    @State private var showWaterInfo = false
    @State private var showWaterSettings = false
    @State private var lastWater: Int?
    @AppStorage("waterContainers") private var waterContainersJSON = ""

    private var today: String { DayKey.today }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.gap) {
                    if let t = store.targets, let p = store.profile {
                        if store.checkInDue { checkInBanner }
                        caloriesCard(t)
                        macrosGrid(t)
                        waterCard(p)
                        weekCard(t)
                        statsGrid(t, p)
                        weightCard
                        proteinCard(t, p)
                    }
                }
                .padding(Layout.margin)
            }
            .screenBackground()
            .navigationTitle("Hoje")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { ModeMenu() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showWeight = true } label: { Label("Pesar", systemImage: "scalemass") }
                }
            }
            .sheet(isPresented: $showWeight) { WeightLogSheet() }
            .sheet(isPresented: $showCheckIn) { CheckInView() }
            .refreshable { await health.sync(into: store) }
        }
    }

    private func weeklyGoalText(_ p: Profile) -> String {
        let weight = store.trendWeight ?? p.weightKg
        let r = Coach.rate(p, weightKg: weight)
        if r.goalReached { return "Peso alvo alcançado: manutenção" }
        let g = Int((r.pct / 100 * weight * 1000).rounded())
        return "\(g > 0 ? "+" : "")\(g) g por semana"
    }

    private var checkInBanner: some View {
        Button { showCheckIn = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.checkmark").font(.title2).foregroundStyle(MacroColor.carbs).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check-in semanal disponível").font(.headline)
                    Text("Revise peso, gordura e gasto e receba as metas da semana.")
                        .font(.subheadline).foregroundStyle(.secondary).fitting(2, scale: 0.8)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .glassCard(tint: MacroColor.carbs)
        }
        .buttonStyle(.plain)
    }

    private func caloriesCard(_ t: Targets) -> some View {
        let eaten = store.totals(on: today)[.kcal] ?? 0
        let goal = Double(store.dayTargets(on: today)?.kcal ?? t.kcal)
        let left = goal - eaten
        return Button(action: openDiary) {
            HStack(spacing: Layout.margin) {
                ZStack {
                    Ring(progress: goal > 0 ? eaten / goal : 0, color: MacroColor.kcal, overColor: .red)
                    VStack(spacing: 0) {
                        Text(formatNumber(abs(left))).font(.title.weight(.bold)).monospacedDigit().fitting(1, scale: 0.5)
                            .foregroundStyle(left < 0 ? Color.red : Color.primary)
                        Text(left >= 0 ? "restantes" : "acima").font(.caption).foregroundStyle(left < 0 ? Color.red : Color.secondary)
                    }
                    .padding(22)
                }
                .frame(width: 140, height: 140)

                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                    GridRow {
                        Text("Meta").foregroundStyle(.secondary)
                        Text(formatNumber(goal)).bold().monospacedDigit()
                    }
                    GridRow {
                        Text("Comido").foregroundStyle(.secondary)
                        Text(formatNumber(eaten)).bold().monospacedDigit().foregroundStyle(left < 0 ? Color.red : Color.primary)
                    }
                    GridRow {
                        Text("Gasto").foregroundStyle(.secondary)
                        Text(formatNumber(Double(t.tdee))).bold().monospacedDigit()
                    }
                }
                .font(.subheadline)
                .fitting(1, scale: 0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .glassCard(tint: MacroColor.kcal)
        }
        .buttonStyle(.plain)
    }

    private func macrosGrid(_ t: Targets) -> some View {
        let n = store.totals(on: today)
        let day = store.dayTargets(on: today)
        let carbsGoal = Double(day?.carbs ?? t.carbs)
        let foods = store.foodsById
        let sugar = store.entries(on: today).reduce(0.0) { $0 + ($1.nutrients(foods[$1.foodId])[.addedSugars] ?? 0) }
        let sugarTotal = store.entries(on: today).reduce(0.0) { acc, e in
            let n = e.nutrients(foods[e.foodId])
            return acc + (n[.sugars] ?? n[.addedSugars] ?? 0)
        }
        return Grid(horizontalSpacing: Layout.gap, verticalSpacing: Layout.gap) {
            GridRow {
                MacroCell(label: "Proteína", value: n[.protein] ?? 0, goal: Double(t.protein), color: MacroColor.protein, overIsBad: false)
                MacroCell(label: "Carbo", value: n[.carbs] ?? 0, goal: carbsGoal, color: MacroColor.carbs)
                MacroCell(label: "Gordura", value: n[.fat] ?? 0, goal: Double(t.fat), color: MacroColor.fat)
                // Açúcar livre é teto (OMS: 5% ou 10% das calorias), não meta. Só o adicionado conta; o total é informação.
                SugarLimitCell(value: sugar, limit: Double(day?.kcal ?? t.kcal) * Double(sugarLimitPct) / 100 / 4, total: sugarTotal)
            }
        }
        .glassCard()
    }

    /// Média dos últimos 7 dias: um dia ruim assusta menos quando a semana está boa.
    /// Água do dia: um botão por recipiente (configuráveis, ex.: garrafa Stanley de 473 ml) e desfazer.
    private func waterCard(_ p: Profile) -> some View {
        let logged = store.state.waterLog[today] ?? 0
        let drinks = store.drinks(on: today)
        let fromDrinks = Int(drinks.reduce(0) { $0 + $1.ml }.rounded())
        let ml = logged + fromDrinks
        let goal = store.waterGoal(on: today) ?? WaterGoal.ml(weightKg: p.weightKg, sex: p.sex, trainingDay: false)
        let trained = goal > WaterGoal.ml(weightKg: p.weightKg, sex: p.sex, trainingDay: false)
        let containers = WaterContainer.load(waterContainersJSON)
        let main = containers.first
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("Água", systemImage: "drop.fill").font(.headline).foregroundStyle(MacroColor.water)
                Spacer()
                Text("\(formatLiters(ml)) / \(formatLiters(goal)) L").font(.subheadline.bold()).monospacedDigit()
                Menu {
                    Button("Meus recipientes", systemImage: "slider.horizontal.3") { showWaterSettings = true }
                    Button("Como a meta é calculada", systemImage: "info.circle") { showWaterInfo = true }
                } label: { Image(systemName: "ellipsis.circle") }
                .foregroundStyle(.secondary)
            }
            ProgressBar(value: Double(ml), goal: Double(goal), color: MacroColor.water, height: 10, overIsBad: false)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(containers) { c in
                        Button {
                            store.addWater(c.ml, on: today)
                            lastWater = c.ml
                        } label: {
                            Label("\(c.name) \(c.ml)", systemImage: "plus")
                        }
                    }
                    Button {
                        store.addWater(-min(lastWater ?? main?.ml ?? 250, logged), on: today)
                        lastWater = nil
                    } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(logged == 0)
                    .accessibilityLabel("Desfazer")
                }
            }
            .buttonStyle(.bordered)
            .tint(MacroColor.water)
            .font(.subheadline)
            if fromDrinks > 0 {
                // Bebidas do diário somam pelo teor de água (refrigerante ≈ 89%, café ≈ 99%…).
                let names = Dictionary(grouping: drinks, by: \.label)
                    .map { ($0.key, $0.value.reduce(0) { $0 + $1.ml }) }
                    .sorted { $0.1 > $1.1 }
                    .map { "\($0.0) \(formatNumber($0.1)) ml" }
                    .joined(separator: ", ")
                Label("+\(formatNumber(Double(fromDrinks))) ml das bebidas do diário: \(names)", systemImage: "cup.and.saucer")
                    .font(.caption).foregroundStyle(.secondary)
            }
            let count = (main != nil && logged > 0) ? "≈ \(formatNumber(Double(logged) / Double(main!.ml), digits: 1)) × \(main!.name). " : ""
            let left = ml >= goal ? "Meta do dia batida." : "Faltam \(formatLiters(goal - ml)) L."
            Text(count + left + (trained ? " Dia de treino: +500 ml na meta." : ""))
                .font(.caption).foregroundStyle(.secondary)
        }
        .glassCard()
        .alert("Meta de água", isPresented: $showWaterInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(WaterGoal.reason(weightKg: p.weightKg, sex: p.sex, trainingDay: trained) + "\n\n" + BeverageWater.reason)
        }
        .sheet(isPresented: $showWaterSettings) { WaterContainersView(json: $waterContainersJSON) }
    }

    private func formatLiters(_ ml: Int) -> String { formatNumber(Double(ml) / 1000, digits: 2) }

    private func weekCard(_ t: Targets) -> some View {
        let days = (0..<7).map { DayKey.adding(-$0, to: today) }
        let w = WeekSummary.compute(days: days, totals: { store.totals(on: $0) },
                                    kcalGoal: { Double(store.dayTargets(on: $0)?.kcal ?? t.kcal) }, proteinGoal: Double(t.protein))
        let fiberGoal = FiberGoal.grams(kcal: Double(t.kcal))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Últimos 7 dias", systemImage: "calendar").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(w.loggedDays) de 7 dias no diário").font(.caption).foregroundStyle(.secondary)
            }
            if w.loggedDays == 0 {
                Text("Registre o diário para ver a média da semana.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    GridRow {
                        weekStat("Média", "\(formatNumber(w.avgKcal)) kcal", "meta \(formatNumber(Double(t.kcal)))", MacroColor.kcal,
                                 over: GoalStatus.isOver(w.avgKcal, goal: Double(t.kcal)))
                        weekStat("Proteína", "\(formatNumber(w.avgProtein)) g", "meta \(t.protein) g", MacroColor.protein)
                        weekStat("Fibra", "\(formatNumber(w.avgFiber)) g", "meta \(formatNumber(fiberGoal)) g", MacroColor.carbs)
                    }
                }
                Text("Na meta de calorias em \(w.kcalOnTarget) de \(w.loggedDays) dias; proteína em \(w.proteinOnTarget) de \(w.loggedDays).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private func weekStat(_ title: String, _ value: String, _ detail: String, _ color: Color, over: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text(value).font(.headline).monospacedDigit().foregroundStyle(over ? Color.red : Color.primary).fitting(1, scale: 0.7)
            Text(detail).font(.caption2).foregroundStyle(.secondary).fitting(1, scale: 0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statsGrid(_ t: Targets, _ p: Profile) -> some View {
        AdaptiveGrid {
            // Suplementação no topo e do tamanho de um card (antes era uma barra inteira no fim da tela).
            supplementsTile
            StatTile(
                title: "Gasto diário",
                value: "\(formatNumber(Double(t.tdee))) kcal",
                detail: t.tdeeSource == .formula ? "Estimado pela fórmula" : "Calculado pelo seu histórico",
                symbol: "flame", color: MacroColor.kcal
            )
            StatTile(
                title: "Peso de tendência",
                value: store.trendWeight.map { "\(formatNumber(($0 * 10).rounded() / 10, digits: 1)) kg" } ?? "–",
                // O objetivo virou o detalhe deste card (um card a menos na grade).
                detail: (store.sortedWeights.last.map { "Última \(formatNumber($0.kg, digits: 1)) kg · " } ?? "") + "\(p.goal.label) · \(weeklyGoalText(p))",
                symbol: "scalemass", color: MacroColor.weight
            )
            // Passos: do Saúde direto ou do Atalhos; sem nenhum, tocar ensina a automação.
            let fromShortcut = store.state.stepsLog[DayKey.today]
            let steps = health.stepsToday ?? fromShortcut
            let goal = stepGoal > 0 ? stepGoal : StepGoal.suggested(goal: p.goal, age: TargetsMath.age(birthDate: p.birthDate))
            Button { showStepsHelp = true } label: {
                StatTile(
                    title: "Passos hoje",
                    value: steps.map { formatNumber(Double($0)) } ?? "–",
                    detail: steps != nil
                        ? "meta \(formatNumber(Double(goal))) · \(Int((Double(steps!) / Double(goal) * 100).rounded()))%"
                        : "Toque para trazer do Saúde",
                    symbol: "figure.walk", color: MacroColor.fat
                )
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showStepsHelp) {
                NavigationStack {
                    ShortcutsHelpView(focus: .steps)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { showStepsHelp = false } }
                        }
                }
            }
        }
    }

    private var weightCard: some View {
        let points = store.sortedWeights.suffix(60)
        let trend = WeightMath.trend(store.state.weights).suffix(60)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Peso", trailing: points.last.map { "\(formatNumber($0.kg, digits: 1)) kg" })
            if points.count >= 2 {
                Chart {
                    ForEach(points) { w in
                        PointMark(x: .value("Dia", DayKey.date(w.date)), y: .value("kg", w.kg))
                            .foregroundStyle(MacroColor.weight.opacity(0.35))
                            .symbolSize(18)
                    }
                    ForEach(trend) { w in
                        LineMark(x: .value("Dia", DayKey.date(w.date)), y: .value("Tendência", w.kg))
                            .foregroundStyle(MacroColor.weight)
                            .interpolationMethod(.catmullRom)
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 160)
            } else {
                Text("Registre pelo menos duas pesagens (ou ligue o Apple Saúde no Perfil) para ver a tendência.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private var supplementsTile: some View {
        let todays = store.activeSupplements.filter { $0.scheduledDoses(on: today) > 0 }
        let planned = todays.reduce(0) { $0 + $1.scheduledDoses(on: today) }
        let taken = todays.reduce(0) { $0 + min($1.scheduledDoses(on: today), store.state.supplementLog[today]?[$1.id] ?? 0) }
        return NavigationLink { SupplementsView() } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label("Suplementos", systemImage: "pills")
                    .font(.caption.weight(.semibold)).foregroundStyle(.green).fitting()
                HStack(alignment: .center, spacing: 8) {
                    Text(planned == 0 ? "–" : "\(taken)/\(planned)")
                        .font(.title2.weight(.bold)).monospacedDigit().fitting(1, scale: 0.5)
                    Spacer(minLength: 4)
                    if planned > 0 {
                        Ring(progress: Double(taken) / Double(planned), color: .green, lineWidth: 5).frame(width: 30, height: 30)
                    }
                }
                Text(planned == 0 ? "Montar protocolo" : taken >= planned ? "Tudo tomado hoje" : "doses hoje")
                    .font(.caption).foregroundStyle(.secondary).fitting(2, scale: 0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .glassCard(padding: 14)
        }
        .buttonStyle(.plain)
    }

    private func proteinCard(_ t: Targets, _ p: Profile) -> some View {
        let range = Targets.proteinPerMealRange(weightKg: p.weightKg)
        let foods = store.foodsById
        let todays = store.entries(on: today)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Proteína por refeição", trailing: "\(range.lowerBound)–\(range.upperBound) g")
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                ForEach(Meal.allCases) { meal in
                    let protein = Diary.totals(todays.filter { $0.meal == meal }, foods: foods)[.protein] ?? 0
                    GridRow {
                        Image(systemName: meal.symbol).foregroundStyle(.secondary).frame(width: 22)
                        Text(meal.label).fitting()
                        ProgressBar(value: protein, goal: Double(range.lowerBound), color: MacroColor.protein, height: 6, overIsBad: false)
                            .gridColumnAlignment(.leading)
                        Text("\(Int(protein.rounded())) g").monospacedDigit().foregroundStyle(.secondary)
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                    .font(.subheadline)
                }
            }
        }
        .glassCard()
    }
}


// MARK: - Recipientes de água

/// Recipiente com um toque para registrar (copo, garrafa, Stanley…). Guardado no aparelho.
struct WaterContainer: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var ml: Int

    static let defaults = [WaterContainer(name: "Copo", ml: 250), WaterContainer(name: "Garrafa", ml: 500)]

    static func load(_ json: String) -> [WaterContainer] {
        guard let data = json.data(using: .utf8), let list = try? JSONDecoder().decode([WaterContainer].self, from: data),
              !list.isEmpty else { return defaults }
        return list
    }

    static func save(_ list: [WaterContainer]) -> String {
        (try? JSONEncoder().encode(list)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

struct WaterContainersView: View {
    @Binding var json: String
    @Environment(\.dismiss) private var dismiss
    @State private var list: [WaterContainer] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach($list) { $c in
                        HStack {
                            TextField("Nome", text: $c.name)
                            TextField("ml", value: $c.ml, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 70)
                            Text("ml").foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { list.remove(atOffsets: $0) }
                    .onMove { list.move(fromOffsets: $0, toOffset: $1) }
                    if list.count < 5 {
                        Button("Adicionar recipiente", systemImage: "plus") {
                            list.append(WaterContainer(name: "Stanley", ml: 473))
                        }
                    }
                } footer: {
                    Text("Cada recipiente vira um botão no cartão de Água: um toque registra a quantidade dele. O primeiro da lista é usado para contar quantos você já tomou (ex.: ≈ 2 × Stanley).")
                }
            }
            .navigationTitle("Meus recipientes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") {
                        let clean = list.filter { $0.ml > 0 }.map { c in
                            var c = c
                            c.name = c.name.trimmingCharacters(in: .whitespaces)
                            if c.name.isEmpty { c.name = "\(c.ml) ml" }
                            c.ml = min(c.ml, 5_000)
                            return c
                        }
                        json = clean.isEmpty ? "" : WaterContainer.save(clean)
                        dismiss()
                    }
                }
            }
            .onAppear { list = WaterContainer.load(json) }
        }
        .presentationDetents([.medium, .large])
    }
}
