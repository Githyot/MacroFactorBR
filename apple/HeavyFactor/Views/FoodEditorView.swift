import HeavyFactorCore
import SwiftUI

/// Revisão do alimento vindo do código de barras ou da foto da tabela (ou cadastro manual).
/// Mostra a grade de nutrientes por 100 g para conferir antes de salvar.
struct FoodEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var draft: FoodDraft
    @State var parsed: ParsedLabel?
    var autoCamera: Bool
    var onSaved: (Food) -> Void

    @State private var showCamera = false
    @State private var reading = false
    @State private var error: String?
    @State private var formID = UUID()

    init(draft: FoodDraft, parsed: ParsedLabel?, autoCamera: Bool, onSaved: @escaping (Food) -> Void) {
        _draft = State(initialValue: draft)
        _parsed = State(initialValue: parsed)
        self.autoCamera = autoCamera
        self.onSaved = onSaved
    }

    private let editable: [NutrientKey] = [.kcal, .protein, .carbs, .sugars, .addedSugars, .fat, .saturatedFat,
                                           .transFat, .fiber, .sodium, .calcium, .iron, .potassium]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        showCamera = true
                    } label: {
                        Label(draft.per100g.isEmpty ? "Fotografar a tabela nutricional" : "Ler a tabela de novo",
                              systemImage: "camera.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    if reading {
                        HStack { ProgressView(); Text("Lendo a tabela…") }
                    }
                    if let error { Text(error).foregroundStyle(.red).font(.footnote) }
                    if let parsed, !parsed.warnings.isEmpty {
                        ForEach(parsed.warnings, id: \.self) { w in
                            Label(w, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
                        }
                    }
                }

                Section("Produto") {
                    TextField("Nome", text: $draft.name)
                    TextField("Marca", text: Binding($draft.brand, default: ""))
                    TextField("Código de barras", text: Binding($draft.barcode, default: ""))
                        .keyboardType(.numberPad)
                    DecimalField(title: "Porção", value: $draft.servingGrams, unit: "g")
                    TextField("Descrição da porção (ex.: 1 scoop)", text: Binding($draft.servingDescription, default: ""))
                }

                Section {
                    ForEach(editable, id: \.self) { key in
                        DecimalField(title: key.label, value: binding(key), unit: key.unit)
                    }
                } header: {
                    Text("Por 100 g")
                } footer: {
                    if let kcal = draft.per100g[.kcal], draft.per100g.atwaterKcal > 0 {
                        Text("Pelos macros dá \(formatNumber(draft.per100g.atwaterKcal)) kcal (rótulo: \(formatNumber(kcal))).")
                    }
                }
                .id(formID) // recria os campos quando a foto preenche os valores
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(draft.barcode.map { "Produto \($0)" } ?? "Novo alimento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") {
                        if draft.per100g[.kcal] == nil { draft.per100g[.kcal] = draft.per100g.atwaterKcal.rounded() }
                        let food = store.addFood(draft, source: parsed != nil ? .label : draft.barcode != nil ? .openfoodfacts : .manual)
                        onSaved(food)
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty || draft.per100g[.protein] == nil && draft.per100g[.kcal] == nil)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in Task { await read(image) } }.ignoresSafeArea()
            }
            .onAppear { if autoCamera, draft.per100g.isEmpty { showCamera = true } }
        }
    }

    private func binding(_ key: NutrientKey) -> Binding<Double?> {
        Binding(get: { draft.per100g[key] }, set: { draft.per100g[key] = $0 })
    }

    private func read(_ image: UIImage) async {
        reading = true
        defer { reading = false }
        do {
            let result = try await LabelOCR.read(image)
            parsed = result
            for (k, v) in result.per100g { draft.per100g[k] = v }
            if let s = result.serving, s.unit == "g" || s.unit == "ml" {
                draft.servingGrams = s.amount
                draft.servingDescription = s.description ?? draft.servingDescription
            }
            error = result.found.isEmpty ? "Não consegui ler a tabela. Tente com mais luz e a tabela reta na foto." : nil
            formID = UUID()
        } catch {
            self.error = "Falha ao ler a foto: \(error.localizedDescription)"
        }
    }
}

extension Binding where Value == String {
    /// Liga um campo de texto a uma String opcional (vazio vira nil).
    init(_ source: Binding<String?>, default fallback: String) {
        self.init(get: { source.wrappedValue ?? fallback },
                  set: { source.wrappedValue = $0.isEmpty ? nil : $0 })
    }
}

/// Registrar um alimento, no estilo do MacroFactor: quantidade + medida (unidade, fatia, colher…, com fração),
/// impacto nas metas do dia e detalhamento de carboidratos, gorduras, proteína e micronutrientes.
struct PortionSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var food: Food
    var date: String
    @State var meal: Meal
    var existing: DiaryEntry?
    var onDone: () -> Void = {}

    @State private var text: String
    @State private var portion: FoodPortion
    @FocusState private var focused: Bool
    private let portions: [FoodPortion]

    init(food: Food, date: String, meal: Meal, existing: DiaryEntry? = nil, onDone: @escaping () -> Void = {}) {
        self.food = food
        self.date = date
        _meal = State(initialValue: meal)
        self.existing = existing
        self.onDone = onDone
        let list = FoodPortions.portions(for: food)
        portions = list
        if let e = existing {
            if let name = e.portion, let p = list.first(where: { $0.name == name }), let q = e.quantity {
                _portion = State(initialValue: p)
                _text = State(initialValue: formatNumber(q, digits: 2))
            } else {
                _portion = State(initialValue: .gram)
                _text = State(initialValue: formatNumber(e.grams, digits: 1))
            }
        } else if let first = list.first, first != .gram {
            _portion = State(initialValue: first)
            _text = State(initialValue: "1")
        } else {
            _portion = State(initialValue: .gram)
            _text = State(initialValue: "100")
        }
    }

    private var quantity: Double? { QuantityParser.parse(text) }
    private var grams: Double { (quantity ?? 0) * portion.grams }

    var body: some View {
        let n = food.per100g.scaled(toGrams: grams)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header(n)
                    impact(n)
                    breakdown(n)
                }
                .padding(Layout.margin)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { quantityBar }
            .screenBackground()
            .navigationTitle(food.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    Picker("Refeição", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: Cabeçalho

    private func header(_ n: Nutrients) -> some View {
        let kcal = max(1, n[.kcal] ?? 0)
        func pct(_ g: Double?, _ kcalPerG: Double) -> Int { Int(((g ?? 0) * kcalPerG / kcal * 100).rounded()) }
        return VStack(alignment: .leading, spacing: 10) {
            if let b = food.brand { Text(b).font(.subheadline).foregroundStyle(.secondary) }
            Grid(horizontalSpacing: 8) {
                GridRow {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(formatNumber(n[.kcal] ?? 0)).font(.system(size: 40, weight: .bold)).monospacedDigit().fitting(1, scale: 0.5)
                        Text("kcal").font(.subheadline).foregroundStyle(.secondary)
                    }
                    macro("Proteína", n[.protein], pct(n[.protein], 4), MacroColor.protein)
                    macro("Gordura", n[.fat], pct(n[.fat], 9), MacroColor.fat)
                    macro("Carbo", n[.carbs], pct(n[.carbs], 4), MacroColor.carbs)
                }
            }
        }
    }

    private func macro(_ title: String, _ g: Double?, _ pct: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(pct)%").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                .background(color.opacity(0.35), in: .capsule)
            Text(formatNumber(g ?? 0, digits: 1)).font(.title3.bold()).monospacedDigit().fitting(1, scale: 0.6)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Impacto nas metas

    private var goals: (kcal: Double, protein: Double, fat: Double, carbs: Double)? {
        guard let t = store.targets else { return nil }
        let day = store.dayTargets(on: date)
        return (Double(day?.kcal ?? t.kcal), Double(t.protein), Double(t.fat), Double(day?.carbs ?? t.carbs))
    }

    @ViewBuilder
    private func impact(_ n: Nutrients) -> some View {
        if let g = goals {
            let eaten = store.totals(on: date)
            let already = existing.map { food.per100g.scaled(toGrams: $0.grams) }
            let before = (eaten[.kcal] ?? 0) - (already?[.kcal] ?? 0)
            VStack(alignment: .leading, spacing: 12) {
                Text("Impacto nas metas").font(.title3.bold())
                Grid(horizontalSpacing: 8) {
                    GridRow {
                        ring("kcal", n[.kcal], g.kcal, MacroColor.kcal)
                        ring("Proteína", n[.protein], g.protein, MacroColor.protein)
                        ring("Gordura", n[.fat], g.fat, MacroColor.fat)
                        ring("Carbo", n[.carbs], g.carbs, MacroColor.carbs)
                    }
                }
                Text("No dia: \(formatNumber(before)) + \(formatNumber(n[.kcal] ?? 0)) = \(formatNumber(before + (n[.kcal] ?? 0))) de \(formatNumber(g.kcal)) kcal")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func ring(_ title: String, _ value: Double?, _ goal: Double, _ color: Color) -> some View {
        let f = goal > 0 ? (value ?? 0) / goal : 0
        return VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 6)
                Circle().trim(from: 0, to: min(1, f)).stroke(color, style: .init(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int((f * 100).rounded()))%").font(.subheadline.bold()).monospacedDigit().fitting(1, scale: 0.6)
            }
            .frame(width: 64, height: 64)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Detalhamento

    @ViewBuilder
    private func breakdown(_ n: Nutrients) -> some View {
        let g = goals
        VStack(alignment: .leading, spacing: 14) {
            Text("Carboidratos").font(.title3.bold())
            bar("Carboidratos", n[.carbs], goal: g?.carbs, unit: "g", color: MacroColor.carbs)
            bar("Fibra", n[.fiber], goal: NutrientKey.fiber.dailyReference, unit: "g", color: MacroColor.carbs)
            if let c = n[.carbs] { row("Líquidos (sem fibra)", max(0, c - (n[.fiber] ?? 0)), unit: "g") }
            if n[.sugars] != nil { row("Açúcares", n[.sugars], unit: "g") }
            if n[.addedSugars] != nil { row("Açúcares adicionados", n[.addedSugars], unit: "g") }
        }
        VStack(alignment: .leading, spacing: 14) {
            Text("Gorduras").font(.title3.bold())
            bar("Gorduras", n[.fat], goal: g?.fat, unit: "g", color: MacroColor.fat)
            if n[.saturatedFat] != nil { row("Saturadas", n[.saturatedFat], unit: "g") }
            if n[.transFat] != nil { row("Trans", n[.transFat], unit: "g") }
            if n[.cholesterol] != nil { row("Colesterol", n[.cholesterol], unit: "mg") }
        }
        VStack(alignment: .leading, spacing: 14) {
            Text("Proteína").font(.title3.bold())
            bar("Proteína", n[.protein], goal: g?.protein, unit: "g", color: MacroColor.protein)
            if n[.leucine] != nil { row("Leucina", n[.leucine], unit: "g") }
        }
        let micros: [NutrientKey] = [.sodium, .potassium, .calcium, .magnesium, .iron, .zinc, .vitaminA, .vitaminC, .vitaminD, .vitaminB12]
        let shown = micros.filter { n[$0] != nil }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Vitaminas e minerais").font(.title3.bold())
                ForEach(shown, id: \.self) { k in
                    bar(k.label, n[k], goal: k.dailyReference, unit: k.unit, color: k.isUpperLimit ? .orange : .teal)
                }
                Text("Percentual do valor diário de referência (ANVISA). Sódio é limite máximo.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func bar(_ title: String, _ value: Double?, goal: Double?, unit: String, color: Color) -> some View {
        let v = value ?? 0
        return VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(goal.map { "\(formatNumber(v, digits: 1)) / \(formatNumber($0, digits: 1)) \(unit)" } ?? "\(formatNumber(v, digits: 1)) \(unit)")
                    .monospacedDigit().foregroundStyle(.secondary)
                if let goal, goal > 0 {
                    Text("\(Int((v / goal * 100).rounded()))%").monospacedDigit().frame(minWidth: 44, alignment: .trailing)
                }
            }
            .font(.subheadline)
            if let goal, goal > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.12))
                        Capsule().fill(color).frame(width: max(3, geo.size.width * min(1, v / goal)))
                    }
                }
                .frame(height: 8)
            }
        }
    }

    private func row(_ title: String, _ value: Double?, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(formatNumber(value ?? 0, digits: 1)) \(unit)").monospacedDigit().foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }

    // MARK: Barra de quantidade

    private var quantityBar: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(portions) { p in
                        Button {
                            choose(p)
                        } label: {
                            Text(p.name)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Capsule().fill(p == portion ? Color.primary : Color.secondary.opacity(0.15)))
                                .foregroundStyle(p == portion ? Color(.systemBackground) : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Layout.margin)
            }
            HStack(spacing: 10) {
                HStack {
                    TextField("1", text: $text)
                        .keyboardType(.numbersAndPunctuation)
                        .focused($focused)
                        .font(.title3.monospacedDigit())
                        .submitLabel(.done)
                    Spacer(minLength: 6)
                    Text(portion == .gram ? "g" : "\(portion.name) • \(formatNumber(portion.grams, digits: 1)) g")
                        .font(.subheadline).foregroundStyle(.secondary).fitting(1, scale: 0.7)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.secondary.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(focused ? Color.accentColor : .clear, lineWidth: 2))
                Button(existing == nil ? "Adicionar" : "Salvar") { save() }
                    .font(.headline)
                    .frame(minWidth: 110, minHeight: 50)
                    .buttonStyle(.glassProminent)
                    .disabled(grams <= 0)
            }
            .padding(.horizontal, Layout.margin)
            if quantity == nil, !text.isEmpty {
                Text("Use números, vírgula ou fração (ex.: 1/2 ou 1 1/2).").font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 10)
        .background(.bar)
    }

    /// Troca a medida mantendo as gramas quando dá (100 g → 2 unidades de 50 g).
    private func choose(_ p: FoodPortion) {
        let g = grams
        portion = p
        if g > 0 {
            let q = g / p.grams
            text = formatNumber(p == .gram ? q : (q * 4).rounded() / 4, digits: 2)
            if QuantityParser.parse(text) == nil { text = p == .gram ? "100" : "1" }
        } else {
            text = p == .gram ? "100" : "1"
        }
    }

    private func save() {
        guard grams > 0 else { return }
        let q = quantity
        if var e = existing {
            e.grams = grams
            e.meal = meal
            e.note = nil
            e.portion = portion == .gram ? nil : portion.name
            e.quantity = portion == .gram ? nil : q
            store.updateEntry(e)
        } else {
            store.addEntry(date: date, meal: meal, foodId: food.id, grams: grams,
                           portion: portion == .gram ? nil : portion.name, quantity: portion == .gram ? nil : q)
        }
        dismiss()
        onDone()
    }
}
