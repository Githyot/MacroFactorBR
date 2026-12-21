import HeavyFactorCore
import SwiftUI

/// Diário: escolhe o dia, mostra a grade de macros e as refeições com os alimentos.
struct DiaryView: View {
    @Environment(AppStore.self) private var store
    @Binding var date: String
    @State private var addingMeal: Meal?
    @State private var editing: DiaryEntry?
    @State private var newCombo: SavedMeal?
    @State private var showSodium = false
    @State private var showAlerts = false
    @AppStorage("sugarLimitPct") private var sugarLimitPct = 10
    /// Relógio da tela: o aviso de proteína aparece no horário mesmo com o Diário aberto.
    @State private var now = Date.now

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DayStrip(date: $date)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    summary
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                .listRowSeparator(.hidden)

                if let imported = store.importedTotals(on: date) {
                    ImportedDaySection(totals: imported)
                }

                ForEach(Meal.allCases) { meal in
                    mealSection(meal)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .listSectionSpacing(Layout.gap)
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    now = .now
                }
            }
            .toolbar {
                // Troca Dieta/Treino fixa no canto esquerdo de todas as abas.
                ToolbarItem(placement: .topBarLeading) { ModeMenu() }
                // Avisos do dia (whey de reserva, alimentos sem sódio) num botão só, para o resumo ficar limpo.
                ToolbarItem(placement: .topBarTrailing) {
                    let n = alertCount
                    Button { showAlerts = true } label: {
                        Image(systemName: n > 0 ? "bell.badge.fill" : "bell")
                            .symbolRenderingMode(n > 0 ? SymbolRenderingMode.multicolor : SymbolRenderingMode.monochrome)
                            .overlay(alignment: .topTrailing) {
                                if n > 0 {
                                    Text("\(n)").font(.caption2.weight(.bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 4).background(Capsule().fill(.red))
                                        .offset(x: 9, y: -8)
                                }
                            }
                    }
                    .accessibilityLabel(n > 0 ? "Avisos do dia, \(n)" : "Avisos do dia")
                }
            }
            .sheet(isPresented: $showAlerts) {
                NavigationStack { DayAlertsView(date: date, now: now) }
            }
            .sheet(item: $addingMeal) { meal in
                NavigationStack { FoodSearchList(date: date, meal: meal, dismissOnAdd: true) }
            }
            .sheet(item: $newCombo) { m in
                SavedMealEditor(savedMeal: m)
            }
            .sheet(isPresented: $showSodium) {
                NavigationStack { SodiumView(date: date) }
            }
            .sheet(item: $editing) { entry in
                if let food = store.foodsById[entry.foodId] {
                    PortionSheet(food: food, date: entry.date, meal: entry.meal, existing: entry)
                }
            }
        }
    }

    private var title: String {
        if date == DayKey.today { return "Hoje" }
        if date == DayKey.adding(-1, to: DayKey.today) { return "Ontem" }
        return DayKey.date(date).formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "pt_BR")))
    }

    private var summary: some View {
        let n = store.totals(on: date)
        let t = store.targets
        let day = store.dayTargets(on: date)
        let foods = store.foodsById
        let sugar = store.entries(on: date).reduce(0.0) { $0 + ($1.nutrients(foods[$1.foodId])[.addedSugars] ?? 0) }
        let sugarTotal = store.entries(on: date).reduce(0.0) { acc, e in
            let n = e.nutrients(foods[e.foodId])
            return acc + (n[.sugars] ?? n[.addedSugars] ?? 0)
        }
        let kcal = n[.kcal] ?? 0
        let kcalGoal = Double(day?.kcal ?? 0)
        let sugarLimit = kcalGoal * Double(sugarLimitPct) / 100 / 4
        let na = store.sodium(on: date)
        // Resumo compacto: calorias numa linha, macros numa linha e fibra/açúcar noutra (três colunas iguais).
        // VStack/HStack em vez de Grid: dentro de uma linha de List o Grid calculava a largura errada.
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Circle().fill(MacroColor.kcal).frame(width: 7, height: 7)
                    Text(formatNumber(kcal)).font(.title3.weight(.bold)).monospacedDigit()
                    Text("/\(formatNumber(kcalGoal)) kcal").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    if kcalGoal > 0 {
                        Text(kcal <= kcalGoal ? "restam \(formatNumber(kcalGoal - kcal))" : "+\(formatNumber(kcal - kcalGoal)) acima")
                            .font(.caption).foregroundStyle(kcal <= kcalGoal ? Color.secondary : Color.red)
                    }
                }
                .fitting(1, scale: 0.7)
                ProgressBar(value: kcal, goal: kcalGoal, color: MacroColor.kcal, height: 6)
            }
            HStack(alignment: .top, spacing: 12) {
                MiniMacro(label: "Proteína", value: n[.protein] ?? 0, goal: Double(t?.protein ?? 0), color: MacroColor.protein)
                MiniMacro(label: "Carbo", value: n[.carbs] ?? 0, goal: Double(day?.carbs ?? 0), color: MacroColor.carbs)
                MiniMacro(label: "Gordura", value: n[.fat] ?? 0, goal: Double(t?.fat ?? 0), color: MacroColor.fat)
            }
            HStack(alignment: .top, spacing: 12) {
                // Fibra: 14 g a cada 1.000 kcal.
                MiniMacro(label: "Fibra", value: n[.fiber] ?? 0, goal: FiberGoal.grams(kcal: kcalGoal), color: MacroColor.carbs)
                // Açúcar livre é teto (OMS: 5% ou 10% das calorias), não meta. Só o adicionado conta; o total é informação.
                MiniMacro(label: "Açúcar", value: sugar, goal: sugarLimit, color: MacroColor.sugar, isLimit: true,
                          note: "total \(formatNumber(sugarTotal)) g")
                // Sódio é teto (padrão 2.000 mg, OMS/ANVISA); o sal equivalente vai embaixo. Toque abre os detalhes.
                Button { showSodium = true } label: {
                    MiniMacro(label: "Sódio", value: na.mg, goal: Double(na.limitMg), unit: "mg", color: MacroColor.sodium, isLimit: true,
                              note: "\(formatNumber(na.saltG, digits: 1)) g de sal")
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .tint(.primary)
                .accessibilityHint("Abre o sódio do dia")
            }
            if store.profile?.carbCycling == true {
                Group {
                    // Ciclo de carboidrato: o dia de treino tem mais carbo e kcal; descanso, menos (a média da semana não muda).
                    let training = store.state.trainingDays.contains(date)
                    Menu {
                        Picker("Este dia é", selection: Binding(get: { training }, set: { store.setTrainingDay(date, $0) })) {
                            Label("Dia de treino", systemImage: "dumbbell.fill").tag(true)
                            Label("Dia de descanso", systemImage: "bed.double").tag(false)
                        }
                        Text("Dia de treino tem mais carbo e calorias; descanso, menos. A média da semana não muda.")
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: training ? "dumbbell.fill" : "bed.double")
                            Text(training ? "Metas de dia de treino" : "Metas de dia de descanso")
                            Image(systemName: "chevron.up.chevron.down").font(.caption2)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.tint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .glassCard()
        .padding(.vertical, 4)
    }

    /// Whey de reserva pendente (no horário da checagem ou com o jantar/ceia registrado).
    private var pendingTopUp: Bool {
        guard let top = store.proteinTopUp(on: date, now: now) else { return false }
        return top.result.status != .met && top.result.status != .small
    }

    private var alertCount: Int {
        (pendingTopUp ? 1 : 0) + (store.sodium(on: date).missing.isEmpty ? 0 : 1)
    }

    @ViewBuilder
    private func mealSection(_ meal: Meal) -> some View {
        let foods = store.foodsById
        let items = store.entries(on: date).filter { $0.meal == meal }
        let totals = Diary.totals(items, foods: foods)
        Section {
            ForEach(items) { e in
                let food = foods[e.foodId]
                let n = e.nutrients(food)
                Button { editing = e } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(food?.name ?? "Alimento não encontrado").fitting(2, scale: 0.85)
                            Text(e.note ?? e.amountLabel)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(formatNumber(n[.kcal] ?? 0)) kcal").monospacedDigit()
                            MacroLine(n: n)
                        }
                        .fitting(1, scale: 0.7)
                        .layoutPriority(1) // os números aparecem inteiros; o nome é que quebra em duas linhas
                    }
                }
                .tint(.primary)
                .swipeActions {
                    Button(role: .destructive) { store.removeEntry(e.id) } label: { Label("Apagar", systemImage: "trash") }
                }
            }
            Button { addingMeal = meal } label: {
                Label("Adicionar alimento", systemImage: "plus")
            }
            if items.count >= 2 {
                Button {
                    newCombo = SavedMeal(name: "", items: items.map(SavedMealItem.init(entry:)), meal: meal)
                } label: {
                    Label("Salvar como prato", systemImage: "square.and.arrow.down.on.square")
                }
            }
        } header: {
            HStack {
                Label(meal.label, systemImage: meal.symbol).font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                if !items.isEmpty {
                    HStack(spacing: 6) {
                        Text("\(formatNumber(totals[.kcal] ?? 0)) kcal").font(.caption).monospacedDigit()
                        MacroLine(n: totals)
                    }
                }
            }
            .fitting(1, scale: 0.7)
        } footer: {
            if items.isEmpty {
                let yesterday = DayKey.adding(-1, to: date)
                if store.entries(on: yesterday).contains(where: { $0.meal == meal }) {
                    Button("Copiar de ontem") { store.copyMeal(meal, from: yesterday, to: date) }
                        .font(.caption)
                }
            }
        }
    }
}

/// Faixa de dias da semana com vidro, para trocar o dia do diário sem sair da tela.
struct DayStrip: View {
    @Binding var date: String
    @Namespace private var ns

    private var days: [String] { (-6...0).map { DayKey.adding($0, to: anchor) } }
    /// Últimos 7 dias até o escolhido (+3 dias para ele ficar no meio), nunca depois de hoje.
    private var anchor: String { min(DayKey.adding(3, to: date), DayKey.today) }

    var body: some View {
        HStack(spacing: 6) {
            Button { date = DayKey.adding(-1, to: date) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.glass)
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(days, id: \.self) { d in
                        let selected = d == date
                        Button { withAnimation(.smooth) { date = d } } label: {
                            VStack(spacing: 2) {
                                Text(DayKey.date(d).formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "pt_BR"))))
                                    .font(.caption2)
                                Text(DayKey.date(d).formatted(.dateTime.day()))
                                    .font(.subheadline.weight(selected ? .bold : .regular))
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(selected ? .regular.tint(MacroColor.kcal.opacity(0.35)).interactive() : .regular.interactive(),
                                     in: .rect(cornerRadius: 14))
                        .glassEffectID(d, in: ns)
                    }
                }
            }
            Button { date = min(DayKey.adding(1, to: date), DayKey.today) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.glass)
                .disabled(date >= DayKey.today)
        }
        .fitting(1, scale: 0.7)
        .padding(.vertical, 4)
    }
}

/// Célula pequena do resumo do Diário: rótulo, "valor/meta g" e barra fina.
/// Com `isLimit` a meta é um teto: a barra fica laranja perto dele e vermelha acima. Sem meta, só o valor.
struct MiniMacro: View {
    var label: String
    var value: Double
    var goal: Double
    var unit: String = "g"
    var color: Color
    var isLimit = false
    var digits = 0
    /// Linha pequena embaixo da barra (ex.: "total 45 g" no açúcar, "1,8 g de sal" no sódio).
    var note: String? = nil

    private var over: Bool { isLimit && goal > 0 && value > goal }
    private var barColor: Color {
        guard isLimit, goal > 0 else { return color }
        if value > goal { return .red }
        return value / goal >= 0.75 ? .orange : color
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if over {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 8)).foregroundStyle(.red)
                } else {
                    Circle().fill(color).frame(width: 6, height: 6)
                }
                Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            .fitting(1, scale: 0.7)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(formatNumber(value, digits: digits)).font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(over ? Color.red : Color.primary)
                Text(goal > 0 ? (isLimit ? "/máx \(formatNumber(goal)) \(unit)" : "/\(formatNumber(goal)) \(unit)") : " \(unit)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .fitting(1, scale: 0.6)
            if goal > 0 {
                ProgressBar(value: value, goal: goal, color: barColor, height: 4)
            } else {
                Color.clear.frame(height: 4)
            }
            if let note {
                Text(note).font(.caption2).foregroundStyle(.secondary).fitting(1, scale: 0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Açúcar como limite a não passar: cinza/verde longe do teto, laranja perto, vermelho acima.
/// Limite da OMS vale para açúcar livre (adicionado, mel, sucos), não para o da fruta inteira nem o do leite.
/// Por isso o cartão compara só o açúcar adicionado com o limite e mostra o total como informação.
struct SugarLimitCell: View {
    var value: Double
    var limit: Double
    var total: Double? = nil

    private var ratio: Double { limit > 0 ? value / limit : 0 }
    private var color: Color {
        if ratio > 1 { return .red }
        if ratio >= 0.75 { return .orange }
        return MacroColor.sugar
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: ratio > 1 ? "exclamationmark.triangle.fill" : "exclamationmark.triangle")
                    .font(.caption2).foregroundStyle(color)
                Text("Aç. adicionado").font(.caption.weight(.semibold)).foregroundStyle(.secondary).fitting()
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(formatNumber(value)).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(ratio > 1 ? .red : .primary)
                // Texto curto: a grade do resumo mede a largura pelo texto mais comprido.
                Text(ratio > 1 ? "+\(formatNumber(value - limit)) g" : "/máx \(formatNumber(limit))")
                    .font(.caption).foregroundStyle(ratio > 1 ? .red : .secondary)
            }
            .fitting(1, scale: 0.5)
            // Barra que enche em direção ao vermelho: não é meta para completar.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Capsule().fill(color.gradient).frame(width: max(6, geo.size.width * min(ratio, 1)))
                }
            }
            .frame(height: 6)
            if let total {
                Text("total \(formatNumber(total)) g").font(.caption2).foregroundStyle(.secondary).fitting()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Sódio do dia: total, sal equivalente, limite escolhido, de onde veio e os alimentos sem o dado.
/// Mesma conta do app Expo e do conector (get_sodium); o limite vai junto na nuvem (sodiumLimitMg).
struct SodiumView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var date: String
    @State private var editingFood: Food?

    var body: some View {
        let na = store.sodium(on: date)
        let limit = Sodium.limit(store.state.sodiumLimitMg)
        let color: Color = na.status == .over ? .red : na.status == .near ? .orange : MacroColor.sodium
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatNumber(na.mg)).font(.largeTitle.weight(.bold)).monospacedDigit()
                            .foregroundStyle(na.status == .over ? Color.red : Color.primary)
                        Text("de máx. \(formatNumber(Double(na.limitMg))) mg").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .fitting(1, scale: 0.6)
                    ProgressBar(value: na.mg, goal: Double(na.limitMg), color: color, height: 8)
                    Text(na.status == .over
                         ? "Passou \(formatNumber(na.mg - Double(na.limitMg))) mg do limite. Equivale a \(formatNumber(na.saltG, digits: 1)) g de sal."
                         : "Cabem mais \(formatNumber(na.leftMg)) mg hoje. Equivale a \(formatNumber(na.saltG, digits: 1)) g de sal.")
                        .font(.subheadline)
                }
                .padding(.vertical, 4)
            } footer: {
                Text("Sódio é teto, não meta. 1 g de sódio = 2,5 g de sal de cozinha (1 colher de chá de sal ≈ 5 g ≈ 2.000 mg de sódio).")
            }

            if !na.missing.isEmpty {
                Section {
                    ForEach(na.missing, id: \.foodId) { m in
                        Button { editingFood = store.foodsById[m.foodId] } label: {
                            LabeledContent {
                                Text("completar").foregroundStyle(.orange)
                            } label: {
                                Text(m.name)
                                Text("\(formatNumber(m.grams)) g no dia")
                            }
                        }
                        .tint(.primary)
                    }
                } header: {
                    Label("Sem dado de sódio", systemImage: "exclamationmark.circle")
                } footer: {
                    Text("Esses alimentos não informam sódio, então o total do dia pode estar abaixo do real. Toque para completar com o valor do rótulo (mg por 100 g).")
                }
            }

            Section("De onde veio") {
                if na.sources.isEmpty {
                    Text("Nenhum sódio registrado neste dia.").foregroundStyle(.secondary)
                }
                ForEach(na.sources.prefix(10), id: \.foodId) { src in
                    LabeledContent(src.name) {
                        Text("\(formatNumber(src.mg)) mg · \(formatNumber(src.pct * 100))%").monospacedDigit()
                    }
                }
            }

            Section {
                Picker(selection: Binding(get: { limit }, set: { store.setSodiumLimit($0) })) {
                    ForEach(Sodium.options, id: \.mg) { o in Text(o.label).tag(o.mg) }
                    if !Sodium.options.contains(where: { $0.mg == limit }) {
                        Text("\(formatNumber(Double(limit))) mg (personalizado)").tag(limit)
                    }
                } label: {
                    Label("Limite diário", systemImage: "exclamationmark.triangle")
                }
            } footer: {
                Text("OMS e ANVISA: até 2.000 mg por dia (5 g de sal). A American Heart Association considera 1.500 mg o ideal e as Academias de Ciências dos EUA usam 2.300 mg como teto. Quem treina pesado e sua muito perde sódio no suor; se o seu médico indicar outro valor, peça ao Claude para ajustar.")
            }
        }
        .navigationTitle("Sódio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
        }
        .sheet(item: $editingFood) { f in
            FoodEditorView(editing: f) { _ in editingFood = nil }
        }
    }
}

/// Avisos do dia num lugar só (botão do sino no Diário): whey de reserva e alimentos sem dado de sódio.
struct DayAlertsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var date: String
    var now: Date
    @State private var showSodium = false

    var body: some View {
        let top = store.proteinTopUp(on: date, now: now)
        let whey = top.flatMap { $0.result.status != .met && $0.result.status != .small ? $0 : nil }
        let na = store.sodium(on: date)
        List {
            if let whey {
                Section {
                    ProteinTopUpCard(date: date, r: whey.result, whey: whey.whey)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                .listRowSeparator(.hidden)
            }
            if !na.missing.isEmpty {
                Section {
                    Button { showSodium = true } label: {
                        LabeledContent {
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        } label: {
                            Label(na.missing.count == 1 ? "1 alimento sem dado de sódio" : "\(na.missing.count) alimentos sem dado de sódio",
                                  systemImage: "exclamationmark.circle")
                                .foregroundStyle(.orange)
                            Text(na.missing.map(\.name).joined(separator: ", ")).lineLimit(2)
                        }
                    }
                    .tint(.primary)
                } footer: {
                    Text("O sódio do dia (\(formatNumber(na.mg)) mg) pode estar abaixo do real. Toque para completar o rótulo desses alimentos.")
                }
            }
            if whey == nil && na.missing.isEmpty {
                ContentUnavailableView("Nada pendente", systemImage: "checkmark.circle",
                                       description: Text("Quando faltar proteína no fim do dia ou algum alimento vier sem sódio, o aviso aparece aqui."))
                    .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Avisos do dia")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
        }
        .navigationDestination(isPresented: $showSodium) { SodiumView(date: date) }
    }
}
