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
    /// Alimento já salvo que está sendo editado (nil = novo).
    var editing: Food? = nil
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

    /// Editar um alimento que já está no app (Fanta sem açúcar, valor errado…): grava por cima, mesmo id.
    init(editing food: Food, onSaved: @escaping (Food) -> Void) {
        _draft = State(initialValue: FoodDraft(name: food.name, brand: food.brand, barcode: food.barcode, per100g: food.per100g,
                                               servingGrams: food.servingGrams, servingDescription: food.servingDescription))
        _parsed = State(initialValue: nil)
        self.autoCamera = false
        self.editing = food
        self.onSaved = onSaved
    }

    private let editable: [NutrientKey] = [.kcal, .protein, .carbs, .sugars, .addedSugars, .fat, .saturatedFat,
                                           .transFat, .fiber, .sodium, .calcium, .iron, .potassium]
    /// O resto (vitaminas, minerais e ômegas) fica recolhido para não alongar o formulário.
    private var moreNutrients: [NutrientKey] {
        NutrientKey.allCases.filter { !editable.contains($0) && $0 != .leucine }
    }
    @State private var showMore = false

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
                        if MacroCheck.isSuspicious(draft.per100g) {
                            Label("As calorias não fecham com os macros: pelos macros dá \(formatNumber(draft.per100g.atwaterKcal)) kcal, e o rótulo diz \(formatNumber(kcal)). Confira proteína, carboidrato e gordura na embalagem.",
                                  systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        } else {
                            Text("Pelos macros dá \(formatNumber(draft.per100g.atwaterKcal)) kcal (rótulo: \(formatNumber(kcal))).")
                        }
                    }
                }
                .id(formID) // recria os campos quando a foto preenche os valores

                Section {
                    DisclosureGroup("Vitaminas, minerais e ômegas", isExpanded: $showMore) {
                        ForEach(moreNutrients, id: \.self) { key in
                            DecimalField(title: key.label, value: binding(key), unit: key.unit)
                        }
                    }
                }
                .id("\(formID)-mais")
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(editing != nil ? "Editar alimento" : draft.barcode.map { "Produto \($0)" } ?? "Novo alimento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", systemImage: "checkmark") {
                        if draft.per100g[.kcal] == nil { draft.per100g[.kcal] = draft.per100g.atwaterKcal.rounded() }
                        if var food = editing {
                            food.name = draft.name
                            food.brand = draft.brand
                            food.barcode = draft.barcode
                            food.per100g = draft.per100g
                            food.servingGrams = draft.servingGrams
                            food.servingDescription = draft.servingDescription
                            store.saveFood(food)
                            onSaved(food)
                        } else {
                            let food = store.addFood(draft, source: parsed != nil ? .label : draft.barcode != nil ? .openfoodfacts : .manual)
                            onSaved(food)
                        }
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
    private let original: Food
    /// O alimento como está agora no app (muda se a pessoa informar o açúcar aqui).
    private var food: Food { store.foodsById[original.id] ?? original }
    @State private var editingFood = false
    var date: String
    @State var meal: Meal
    var existing: DiaryEntry?
    @State private var askingSugar = false
    @State private var sugarText = ""
    var onDone: () -> Void = {}

    @State private var text: String
    @State private var portion: FoodPortion
    @FocusState private var focused: Bool
    @State private var measuringYield = false
    private let basePortions: [FoodPortion]

    /// Medidas caseiras + "g pronto – airfryer/assado" etc. (peso cru × pronto, com os fatores medidos).
    private var portions: [FoodPortion] {
        var list = basePortions
        let prep = store.preparationPortions(for: food)
        if !prep.isEmpty, let i = list.firstIndex(of: .gram) { list.insert(contentsOf: prep, at: i) } else { list += prep }
        if Preparation.from(portionName: portion.name) != nil, !list.contains(where: { $0.name == portion.name }) {
            list.insert(portion, at: 0)
        }
        return list
    }

    init(food: Food, date: String, meal: Meal, existing: DiaryEntry? = nil, onDone: @escaping () -> Void = {}) {
        self.original = food
        self.date = date
        _meal = State(initialValue: meal)
        self.existing = existing
        self.onDone = onDone
        let list = FoodPortions.portions(for: food)
        basePortions = list
        if let e = existing {
            if let name = e.portion, Preparation.from(portionName: name) != nil, let q = e.quantity, q > 0 {
                // Pesado pronto: guarda a conversão usada no lançamento.
                _portion = State(initialValue: FoodPortion(name, e.grams / q))
                _text = State(initialValue: formatNumber(q, digits: 1))
            } else if let name = e.portion, let p = list.first(where: { $0.name == name }), let q = e.quantity {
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

    /// "g", "ml" ou "lata • 350 ml" (bebidas em ml).
    private var unitLabel: String {
        if portion == .gram || portion.name == "ml" { return portion.name }
        if Preparation.from(portionName: portion.name) != nil {
            return "\(portion.name) • \(formatNumber(grams, digits: 0)) g no diário"
        }
        if portion.name == FoodPortions.wholeFruitName {
            return "g com casca • \(formatNumber(grams, digits: 0)) g se come"
        }
        let u = FoodPortions.isLiquid(food) ? "ml" : "g"
        return "\(portion.name) • \(formatNumber(portion.grams, digits: 1)) \(u)"
    }
    private var grams: Double { (quantity ?? 0) * portion.grams }

    var body: some View {
        let n = food.per100g.scaled(toGrams: grams)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header(n)
                    if MacroCheck.isSuspicious(food.per100g) {
                        Button { editingFood = true } label: {
                            Label("As calorias deste alimento não fecham com os macros (dá \(formatNumber(food.per100g.atwaterKcal)) kcal pelos macros, \(formatNumber(food.per100g[.kcal] ?? 0)) no cadastro). Toque para corrigir.",
                                  systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                    impact(n)
                    preparation
                    breakdown(n)
                    tips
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
                ToolbarItem(placement: .primaryAction) {
                    Button("Editar alimento", systemImage: "pencil") { editingFood = true }
                }
                ToolbarItem(placement: .principal) {
                    Picker("Refeição", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .presentationDetents([.large])
        .sheet(isPresented: $editingFood) {
            FoodEditorView(editing: food) { _ in editingFood = false }
        }
        .sheet(isPresented: $measuringYield) {
            YieldSheet(food: food)
        }
        .onChange(of: store.state.cookingFactors[food.id]) { _, _ in
            // Fator novo: a medida "g pronto" escolhida passa a usar a conta nova.
            if Preparation.from(portionName: portion.name) != nil, let p = portions.first(where: { $0.name == portion.name && $0 != portion }) {
                portion = p
            }
        }
    }

    // MARK: Peso cru × pronto

    @ViewBuilder
    private var preparation: some View {
        let options = Preparation.options(for: food, measured: store.state.cookingFactors[food.id] ?? [:])
        if food.kind == nil || food.kind == .food, food.source != .recipe {
            VStack(alignment: .leading, spacing: 8) {
                Text("Peso cru × pronto").font(.title3.bold())
                if options.isEmpty {
                    Text("Pesou cru e pronto? Salve o rendimento e registre pelo peso do prato.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Cadastrado \(Preparation.base(of: food).label). Escolha \"g pronto\" na barra de baixo e digite o que a balança mostra.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ForEach(options.filter { $0.prep != .raw }) { o in
                        HStack {
                            Text(o.prep.label.capitalized(with: Locale(identifier: "pt_BR")))
                            Spacer()
                            Text("rende \(formatNumber(o.factor, digits: 2))×\(o.measured ? " (medido)" : "")")
                                .monospacedDigit().foregroundStyle(o.measured ? Color.primary : .secondary)
                        }
                        .font(.subheadline)
                    }
                }
                Button { measuringYield = true } label: {
                    Label("Medir rendimento (pesei cru e pronto)", systemImage: "scalemass")
                }
                .font(.subheadline)
                Text("O fator só converte a água. Óleo e tempero entram num prato em lote, com o peso final.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Cabeçalho

    private func header(_ n: Nutrients) -> some View {
        let kcal = max(1, n[.kcal] ?? 0)
        func pct(_ g: Double?, _ kcalPerG: Double) -> Int { Int(((g ?? 0) * kcalPerG / kcal * 100).rounded()) }
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name).font(.title3.weight(.semibold)).fitting(2, scale: 0.8)
                if let b = food.brand { Text(b).font(.subheadline).foregroundStyle(.secondary) }
            }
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

    // MARK: Dicas (limpeza, armazenamento, preparo)

    @ViewBuilder
    private var tips: some View {
        let list = FoodTips.tips(for: food)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text("Dicas").font(.title3.bold())
                ForEach(list) { t in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(t.kindLabel.uppercased(), systemImage: t.symbol)
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(t.title).font(.headline)
                        Text(t.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        ForEach(t.sources, id: \.url) { src in
                            if let url = URL(string: src.url) {
                                Link(src.name, destination: url).font(.caption)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Detalhamento

    @ViewBuilder
    private func breakdown(_ n: Nutrients) -> some View {
        let g = goals
        VStack(alignment: .leading, spacing: 14) {
            Text("Carboidratos").font(.title3.bold())
            bar("Carboidratos", n[.carbs], goal: g?.carbs, unit: "g", color: MacroColor.carbs)
            bar("Fibra", n[.fiber], goal: goals.map { FiberGoal.grams(kcal: $0.kcal) } ?? NutrientKey.fiber.dailyReference, unit: "g", color: MacroColor.carbs)
            if let c = n[.carbs] { row("Carbo líquido (sem fibra)", max(0, c - (n[.fiber] ?? 0)), unit: "g") }
            if n[.sugars] != nil || n[.addedSugars] != nil {
                row("Açúcares", n[.sugars] ?? n[.addedSugars], unit: "g")
            } else if (n[.carbs] ?? 0) > 0 {
                sugarMissingRow
            }
            if n[.addedSugars] != nil { row("Açúcares adicionados", n[.addedSugars], unit: "g") }
        }
        VStack(alignment: .leading, spacing: 14) {
            Text("Gorduras").font(.title3.bold())
            bar("Gorduras", n[.fat], goal: g?.fat, unit: "g", color: MacroColor.fat)
            if n[.saturatedFat] != nil { row("Saturadas", n[.saturatedFat], unit: "g") }
            if n[.transFat] != nil { row("Trans", n[.transFat], unit: "g") }
            if n[.cholesterol] != nil { row("Colesterol", n[.cholesterol], unit: "mg") }
            if n[.omega3] != nil { row("Ômega-3", n[.omega3], unit: "g") }
            if n[.epaDha] != nil { row("EPA + DHA", n[.epaDha], unit: "g") }
            if n[.omega6] != nil { row("Ômega-6", n[.omega6], unit: "g") }
        }
        VStack(alignment: .leading, spacing: 14) {
            Text("Proteína").font(.title3.bold())
            bar("Proteína", n[.protein], goal: g?.protein, unit: "g", color: MacroColor.protein)
            if n[.leucine] != nil { row("Leucina", n[.leucine], unit: "g") }
        }
        let micros: [NutrientKey] = [.sodium, .potassium, .calcium, .magnesium, .iron, .zinc, .phosphorus, .copper, .manganese,
                                     .selenium, .iodine, .vitaminA, .vitaminC, .vitaminD, .vitaminE, .vitaminK, .thiamin,
                                     .riboflavin, .niacin, .pantothenicAcid, .vitaminB6, .folate, .biotin, .vitaminB12, .choline]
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

    /// O cadastro não trouxe o açúcar: dá para informar aqui (refrigerante, suco, doce…).
    private var sugarMissingRow: some View {
        HStack {
            Text("Açúcares")
            Spacer()
            if store.state.customFoods[food.id] != nil {
                Menu("Não informado") {
                    Button("Todo o carboidrato é açúcar") {
                        let c = (food.per100g[.carbs] ?? 0) - (food.per100g[.fiber] ?? 0)
                        setSugar(max(0, c))
                    }
                    Button("Digitar por 100 \(FoodPortions.isLiquid(food) ? "ml" : "g")…") {
                        sugarText = ""
                        askingSugar = true
                    }
                }
                .font(.subheadline)
            } else {
                Text("não informado na TACO").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .alert("Açúcar por 100 \(FoodPortions.isLiquid(food) ? "ml" : "g")", isPresented: $askingSugar) {
            TextField("Ex.: 10,6", text: $sugarText).keyboardType(.decimalPad)
            Button("Salvar") { if let v = QuantityParser.parse(sugarText), v >= 0 { setSugar(v) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Está na tabela da embalagem, em \"Açúcares totais\".")
        }
    }

    private func setSugar(_ per100: Double) {
        var f = food
        f.per100g[.sugars] = (per100 * 10).rounded() / 10
        store.saveFood(f)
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
                                .background(Capsule().fill(p.name == portion.name ? Color.primary : Color.secondary.opacity(0.15)))
                                .foregroundStyle(p.name == portion.name ? Color(.systemBackground) : Color.primary)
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
                    Text(unitLabel)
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
        // Peso pronto: a pessoa digita o que a balança mostra.
        if Preparation.from(portionName: p.name) != nil {
            let wasWeight = portion == .gram || Preparation.from(portionName: portion.name) != nil
            portion = p
            if !wasWeight || quantity == nil { text = "100" }
            return
        }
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

/// Medir o rendimento de um alimento num preparo: pesa cru, depois pronto, e o app guarda o fator.
struct YieldSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var food: Food
    @State private var prep: Preparation = .roasted
    @State private var rawText = ""
    @State private var cookedText = ""

    private var factor: Double? {
        guard let r = QuantityParser.parse(rawText), let c = QuantityParser.parse(cookedText) else { return nil }
        return Preparation.measuredFactor(raw: r, cooked: c)
    }
    private var saved: Double? { store.state.cookingFactors[food.id]?[prep.rawValue] }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Preparo", selection: $prep) {
                        ForEach(Preparation.allCases.filter { $0 != .raw }) { Text($0.label).tag($0) }
                    }
                    HStack {
                        TextField("Peso cru", text: $rawText).keyboardType(.decimalPad)
                        Text("g cru").foregroundStyle(.secondary)
                    }
                    HStack {
                        TextField("Peso pronto", text: $cookedText).keyboardType(.decimalPad)
                        Text("g pronto").foregroundStyle(.secondary)
                    }
                } footer: {
                    if let factor {
                        Text("Rende \(formatNumber(factor, digits: 2))×: 100 g prontos = \(formatNumber(100 / factor, digits: 0)) g crus. Vale mais que o padrão\(Preparation.defaultFactor(food, prep).map { " (\(formatNumber($0, digits: 2)))" } ?? "").")
                    } else {
                        Text("Pese uma vez o alimento cru e depois de pronto, sem o recipiente.")
                    }
                }
                if saved != nil {
                    Section {
                        Button("Voltar ao padrão", role: .destructive) {
                            store.setCookingFactor(foodId: food.id, prep: prep, factor: nil)
                            dismiss()
                        }
                    } footer: {
                        Text("Medido: rende \(formatNumber(saved ?? 0, digits: 2))×.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Rendimento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        store.setCookingFactor(foodId: food.id, prep: prep, factor: factor)
                        dismiss()
                    }
                    .disabled(factor == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
