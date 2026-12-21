import HeavyFactorCore
import SwiftUI

/// Diário: escolhe o dia, mostra a grade de macros e as refeições com os alimentos.
struct DiaryView: View {
    @Environment(AppStore.self) private var store
    @Binding var date: String
    @State private var addingMeal: Meal?
    @State private var editing: DiaryEntry?
    @State private var newCombo: SavedMeal?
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

                // Whey de reserva: aparece no horário da checagem ou com o jantar/ceia registrado.
                if let top = store.proteinTopUp(on: date, now: now), top.result.status != .met, top.result.status != .small {
                    Section {
                        ProteinTopUpCard(date: date, r: top.result, whey: top.whey)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    .listRowSeparator(.hidden)
                }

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
            }
            .sheet(item: $addingMeal) { meal in
                NavigationStack { FoodSearchList(date: date, meal: meal, dismissOnAdd: true) }
            }
            .sheet(item: $newCombo) { m in
                SavedMealEditor(savedMeal: m)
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
        // Resumo compacto: calorias numa linha, macros numa linha e fibra/açúcar noutra (três colunas iguais).
        // VStack/HStack em vez de Grid: dentro de uma linha de List o Grid calculava a largura errada.
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Circle().fill(MacroColor.kcal).frame(width: 7, height: 7)
                    Text(formatNumber(kcal)).font(.title3.weight(.bold)).monospacedDigit()
                        .foregroundStyle(kcalGoal > 0 && kcal > kcalGoal ? Color.red : Color.primary)
                    Text("/\(formatNumber(kcalGoal)) kcal").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 6)
                    if kcalGoal > 0 {
                        Text(kcal <= kcalGoal ? "restam \(formatNumber(kcalGoal - kcal))" : "+\(formatNumber(kcal - kcalGoal)) acima")
                            .font(.caption).foregroundStyle(kcal <= kcalGoal ? Color.secondary : Color.red)
                    }
                }
                .fitting(1, scale: 0.7)
                ProgressBar(value: kcal, goal: kcalGoal, color: MacroColor.kcal, height: 6, tolerance: 0)
            }
            HStack(alignment: .top, spacing: 12) {
                MiniMacro(label: "Proteína", value: n[.protein] ?? 0, goal: Double(t?.protein ?? 0), color: MacroColor.protein, overIsBad: false)
                MiniMacro(label: "Carbo", value: n[.carbs] ?? 0, goal: Double(day?.carbs ?? 0), color: MacroColor.carbs)
                MiniMacro(label: "Gordura", value: n[.fat] ?? 0, goal: Double(t?.fat ?? 0), color: MacroColor.fat)
            }
            HStack(alignment: .top, spacing: 12) {
                // Fibra: 14 g a cada 1.000 kcal.
                MiniMacro(label: "Fibra", value: n[.fiber] ?? 0, goal: FiberGoal.grams(kcal: kcalGoal), color: MacroColor.carbs, overIsBad: false)
                // Açúcar livre é teto (OMS: 5% ou 10% das calorias), não meta. Só o adicionado conta; o total é informação.
                MiniMacro(label: "Aç. adicionado", value: sugar, goal: sugarLimit, color: MacroColor.sugar, isLimit: true)
                MiniMacro(label: "Aç. total", value: sugarTotal, goal: 0, color: MacroColor.sugarNatural)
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
    /// Meta comum (carbo, gordura): passar 5% fica vermelho. Proteína e fibra são mínimos e passam com `false`.
    var overIsBad = true

    private var over: Bool {
        isLimit ? (goal > 0 && value > goal) : (overIsBad && GoalStatus.isOver(value, goal: goal))
    }
    private var barColor: Color {
        guard isLimit, goal > 0 else { return over ? .red : color }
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
                Text(formatNumber(value)).font(.subheadline.weight(.bold)).monospacedDigit()
                    .foregroundStyle(over ? Color.red : Color.primary)
                Text(goal > 0 ? (isLimit ? "/máx \(formatNumber(goal)) \(unit)" : "/\(formatNumber(goal)) \(unit)") : " \(unit)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .fitting(1, scale: 0.6)
            if goal > 0 {
                ProgressBar(value: value, goal: goal, color: barColor, height: 4, overIsBad: overIsBad)
            } else {
                Color.clear.frame(height: 4)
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
