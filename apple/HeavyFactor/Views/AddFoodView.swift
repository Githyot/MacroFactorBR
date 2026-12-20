import HeavyFactorCore
import SwiftUI

/// Aba "Adicionar": escanear código de barras, fotografar a tabela, cadastrar à mão ou buscar na TACO.
struct AddFoodView: View {
    var date: String
    @State private var meal = Meal.default()

    var body: some View {
        NavigationStack {
            FoodSearchList(date: date, meal: meal, dismissOnAdd: false, mealPicker: $meal)
        }
    }
}

enum AddRoute: Identifiable {
    case scanner
    case editor(FoodDraft, ParsedLabel?, autoCamera: Bool)
    case portion(Food)
    case savedMeal(SavedMeal)
    case mealEditor(SavedMeal)

    var id: String {
        switch self {
        case .scanner: "scanner"
        case let .editor(d, _, _): "editor-\(d.barcode ?? d.name)"
        case let .portion(f): "portion-\(f.id)"
        case let .savedMeal(m): "meal-\(m.id)"
        case let .mealEditor(m): "meal-editor-\(m.id)"
        }
    }
}

/// Lista de busca reaproveitada pela aba Adicionar e pelo "+" de cada refeição no Diário.
struct FoodSearchList: View {
    @Environment(AppStore.self) private var store
    @Environment(CloudSyncService.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    var date: String
    var meal: Meal
    var dismissOnAdd: Bool
    var mealPicker: Binding<Meal>?

    @State private var query = ""
    @State private var route: AddRoute?
    @State private var lookingUp: String?
    @State private var message: String?
    /// Produtos da Open Food Facts para o que foi digitado (Fanta, Fini, lasanha…).
    @State private var offResults: [FoodDraft] = []
    @State private var offLoading = false
    @State private var offFailed = false
    @State private var offQuery = ""

    private var currentMeal: Meal { mealPicker?.wrappedValue ?? meal }

    var body: some View {
        List {
            Section {
                actionGrid
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                if let mealPicker {
                    Picker("Refeição", selection: mealPicker) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                }
                if let lookingUp {
                    HStack {
                        ProgressView()
                        Text("Buscando o produto \(lookingUp)…").font(.subheadline).fitting(2)
                    }
                }
                if let message {
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .listRowSeparator(.hidden)

            let meals = Array(store.state.savedMeals.values)
            if query.isEmpty {
                if let suggestion = MealSuggestion.suggest(store.state.entries, meal: currentMeal, today: date, foods: store.foodsById) {
                    Section {
                        Button { route = .savedMeal(suggestion) } label: { SavedMealRow(meal: suggestion) }
                            .tint(.primary)
                            .swipeActions(edge: .leading) {
                                Button {
                                    store.logSavedMeal(suggestion, date: date, meal: currentMeal)
                                    message = "Prato sugerido adicionado em \(currentMeal.label)."
                                    if dismissOnAdd { dismiss() }
                                } label: { Label("Adicionar", systemImage: "plus") }
                                .tint(MacroColor.carbs)
                            }
                    } header: {
                        Label("Sugerido para \(currentMeal.label.lowercased())", systemImage: "sparkles")
                    } footer: {
                        Text("O que você mais come nessa refeição. Toque para conferir e ajustar as quantidades, ou arraste para a direita para adicionar direto.")
                    }
                }
                Section {
                    ForEach(SavedMeal.sorted(meals, for: currentMeal)) { mealRow($0) }
                    Button { route = .mealEditor(SavedMeal(name: "", items: [], meal: currentMeal)) } label: {
                        Label("Criar prato", systemImage: "plus.circle")
                    }
                } header: {
                    Text("Pratos salvos")
                } footer: {
                    if meals.isEmpty {
                        Text("Junte o que você come sempre (ex.: arroz, feijão e frango) e registre tudo com um toque. No Diário, \"Salvar como prato\" guarda uma refeição já registrada.")
                    }
                }
                let recent = Diary.recentFoodIds(store.state.entries, meal: currentMeal).compactMap { store.foodsById[$0] }
                if !recent.isEmpty {
                    Section("Recentes nesta refeição") { ForEach(recent) { row($0) } }
                }
                let favorites = store.state.favorites.compactMap { store.foodsById[$0] }
                if !favorites.isEmpty {
                    Section("Favoritos") { ForEach(favorites) { row($0) } }
                }
                let mine = store.state.customFoods.values.filter { $0.archived != true }.sorted { $0.name < $1.name }
                if !mine.isEmpty {
                    Section("Meus alimentos") { ForEach(mine) { row($0) } }
                }
            } else {
                let found = SavedMeal.sorted(SavedMeal.search(meals, query: query, foods: store.foodsById), for: currentMeal)
                if !found.isEmpty {
                    Section("Pratos salvos") { ForEach(found) { mealRow($0) } }
                }
                let local = Array(FoodSearch.search(store.allFoods, query: query).prefix(80))
                if !local.isEmpty {
                    Section("Resultados") { ForEach(local) { row($0) } }
                }
                offSection
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $query, prompt: "Buscar alimento (ex.: frango, aipim, whey)")
        .navigationTitle(dismissOnAdd ? currentMeal.label : "Adicionar")
        .navigationBarTitleDisplayMode(dismissOnAdd ? .inline : .large)
        .toolbar {
            if dismissOnAdd {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
            } else {
                ToolbarItem(placement: .topBarLeading) { ModeMenu() }
            }
        }
        .sheet(item: $route) { r in
            switch r {
            case .scanner:
                ScannerSheet { code in
                    route = nil
                    Task { await handle(code: code) }
                }
            case let .editor(draft, parsed, autoCamera):
                FoodEditorView(draft: draft, parsed: parsed, autoCamera: autoCamera) { food in
                    route = .portion(food)
                }
            case let .portion(food):
                PortionSheet(food: food, date: date, meal: currentMeal) {
                    if dismissOnAdd { dismiss() }
                }
            case let .savedMeal(m):
                SavedMealSheet(savedMeal: m, date: date, meal: currentMeal) {
                    if dismissOnAdd { dismiss() }
                }
            case let .mealEditor(m):
                SavedMealEditor(savedMeal: m)
            }
        }
        .task(id: query) { await searchOFF() }
        .onAppear { OfflineFoodBase.preload() }
        .task {
            if !dismissOnAdd, ScreenshotMode.shot == "search" { query = "fanta" }
            if !dismissOnAdd, route == nil, let r = ScreenshotMode.initialRoute(store) {
                try? await Task.sleep(for: .milliseconds(600))
                route = r
            }
        }
    }

    /// Três ações principais numa grade de vidro de largura fixa (não vazam da tela).
    private var actionGrid: some View {
        GlassEffectContainer(spacing: Layout.gap) {
            Grid(horizontalSpacing: Layout.gap, verticalSpacing: Layout.gap) {
                GridRow {
                    actionButton("Código de barras", "barcode.viewfinder", MacroColor.kcal) { route = .scanner }
                    actionButton("Foto da tabela", "camera.viewfinder", MacroColor.protein) {
                        route = .editor(FoodDraft(), nil, autoCamera: true)
                    }
                    actionButton("Cadastrar", "square.and.pencil", MacroColor.carbs) {
                        route = .editor(FoodDraft(), nil, autoCamera: false)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func actionButton(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title2).foregroundStyle(color)
                Text(title).font(.caption.weight(.semibold)).multilineTextAlignment(.center).fitting(2, scale: 0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Layout.innerCorner))
    }

    private func row(_ food: Food) -> some View {
        Button { route = .portion(food) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name).fitting(2, scale: 0.85)
                    Text([food.source == .tbca ? "TBCA" : nil, food.brand, food.category].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(formatNumber(food.per100g[.kcal] ?? 0)) kcal").monospacedDigit()
                    MacroLine(n: food.per100g, suffix: "/100 g")
                }
                .fitting(1, scale: 0.7)
            }
        }
        .tint(.primary)
        .swipeActions(edge: .leading) {
            Button { store.toggleFavorite(food.id) } label: {
                Label("Favorito", systemImage: store.state.favorites.contains(food.id) ? "star.slash" : "star")
            }
            .tint(.yellow)
        }
    }

    @ViewBuilder
    private var offSection: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.count >= 3 {
            Section {
                if offLoading && offResults.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Buscando produtos na Open Food Facts…").font(.subheadline).foregroundStyle(.secondary)
                    }
                } else if offResults.isEmpty && offQuery == q {
                    Text(offFailed ? "Não deu para buscar na Open Food Facts agora (sem internet ou muitas buscas seguidas). Tente de novo em instantes ou escaneie o código de barras."
                                   : "Nenhum produto com tabela na Open Food Facts. Escaneie o código de barras ou fotografe a tabela.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(Array(offResults.enumerated()), id: \.offset) { _, d in offRow(d) }
            } header: {
                HStack {
                    Text("Produtos (Open Food Facts)")
                    if offLoading && !offResults.isEmpty { ProgressView().controlSize(.mini) }
                }
            } footer: {
                if !offResults.isEmpty {
                    Text("Base aberta e colaborativa, produtos do Brasil primeiro e sem precisar de internet. Confira a tabela na embalagem se algo parecer estranho. \(OfflineFoodBase.attribution)")
                }
            }
        }
    }

    private func offRow(_ d: FoodDraft) -> some View {
        Button { pick(d) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.name).fitting(2, scale: 0.85)
                    Text([d.brand, d.servingDescription].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(formatNumber(d.per100g[.kcal] ?? 0)) kcal").monospacedDigit()
                    MacroLine(n: d.per100g, suffix: "/100 g")
                }
                .fitting(1, scale: 0.7)
            }
        }
        .tint(.primary)
    }

    /// Guarda o produto em "Meus alimentos" (uma vez só, pelo código de barras) e abre a porção.
    private func pick(_ d: FoodDraft) {
        if let code = d.barcode,
           let existing = store.state.customFoods.values.first(where: { $0.barcode == code }) {
            if existing.archived == true {
                var f = existing
                f.archived = nil
                store.saveFood(f)
                route = .portion(f)
            } else {
                route = .portion(existing)
            }
            return
        }
        route = .portion(store.addFood(d, source: .openfoodfacts))
    }

    /// Espera a pessoa parar de digitar e busca na Open Food Facts (a API limita a 10 buscas por minuto).
    private func searchOFF() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 3 else {
            offResults = []
            offQuery = ""
            return
        }
        if q == offQuery { return }
        // Primeiro a base do Brasil que vem dentro do app (na hora, sem internet)…
        var local: [FoodDraft] = []
        if let base = await OfflineFoodBase.shared() {
            local = await Task.detached(priority: .userInitiated) { base.search(q).map(\.draft) }.value
            if Task.isCancelled { return }
            offResults = local
            if !local.isEmpty { offQuery = q }
        }
        // …depois a base do HeavyFactor (rótulos conferidos e da comunidade), quando o conector está ligado…
        try? await Task.sleep(for: .milliseconds(500))
        if Task.isCancelled { return }
        if let hits = await cloud.catalog(store, "search_food_catalog", ["q": q, "max_results": 30]) {
            if Task.isCancelled { return }
            local = FoodCatalog.merge(local: local, online: hits)
            offResults = local
            if !local.isEmpty { offQuery = q }
        }
        // …e por fim a busca online da Open Food Facts, para produtos novos que ainda não estão nas bases.
        try? await Task.sleep(for: .milliseconds(400))
        if Task.isCancelled { return }
        offLoading = true
        offFailed = false
        defer { offLoading = false }
        do {
            let r = try await OpenFoodFacts.search(q)
            if Task.isCancelled { return }
            let known = Set(local.compactMap(\.barcode))
            offResults = local + r.filter { $0.barcode == nil || !known.contains($0.barcode!) }
        } catch {
            if Task.isCancelled { return }
            offResults = local
            offFailed = local.isEmpty
        }
        offQuery = q
    }

    private func mealRow(_ m: SavedMeal) -> some View {
        Button { route = .savedMeal(m) } label: { SavedMealRow(meal: m) }
            .tint(.primary)
            .swipeActions {
                Button(role: .destructive) { store.deleteSavedMeal(m.id) } label: { Label("Apagar", systemImage: "trash") }
                Button { route = .mealEditor(m) } label: { Label("Editar", systemImage: "pencil") }
                    .tint(.blue)
            }
            .swipeActions(edge: .leading) {
                // Registra direto, sem abrir a folha.
                Button {
                    store.logSavedMeal(m, date: date, meal: currentMeal)
                    message = "\(m.name) adicionado em \(currentMeal.label)."
                    if dismissOnAdd { dismiss() }
                } label: { Label("Adicionar", systemImage: "plus") }
                .tint(MacroColor.carbs)
            }
    }

    /// Código lido: primeiro os alimentos já cadastrados, depois a base do HeavyFactor (com o conector ligado),
    /// a base embutida, a Open Food Facts e por fim a foto da tabela.
    private func handle(code: String) async {
        message = nil
        if let food = store.food(barcode: code) {
            route = .portion(food)
            return
        }
        lookingUp = code
        let hit = await cloud.catalog(store, "food_by_barcode", ["code": code])?.first
        lookingUp = nil
        if let hit {
            if hit.status != "verified" { message = "Rótulo enviado por outro usuário, ainda não conferido: compare com a embalagem." }
            route = .editor(hit.draft, nil, autoCamera: false)
            return
        }
        if let p = await OfflineFoodBase.shared()?.product(barcode: code) {
            route = .editor(p.draft, nil, autoCamera: false)
            return
        }
        lookingUp = code
        defer { lookingUp = nil }
        let draft = try? await OpenFoodFacts.fetch(barcode: code)
        if let draft {
            route = .editor(draft, nil, autoCamera: false)
        } else {
            message = "Produto \(code) não está na Open Food Facts. Fotografe a tabela nutricional para cadastrar."
            route = .editor(FoodDraft(barcode: code), nil, autoCamera: true)
        }
    }
}

/// Folha com a câmera de código de barras e um botão para digitar o código.
struct ScannerSheet: View {
    var onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if BarcodeScannerView.isSupported {
                    BarcodeScannerView(onCode: onCode).ignoresSafeArea()
                } else {
                    ContentUnavailableView("Câmera indisponível", systemImage: "barcode.viewfinder",
                                           description: Text("Digite o código de barras abaixo."))
                }
                HStack(spacing: Layout.gap) {
                    TextField("Digitar código", text: $typed)
                        .keyboardType(.numberPad)
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .glassEffect(.regular, in: .capsule)
                    Button("Buscar") { onCode(typed.filter(\.isNumber)) }
                        .buttonStyle(.glassProminent)
                        .disabled(typed.filter(\.isNumber).count < 8)
                }
                .padding(Layout.margin)
            }
            .navigationTitle("Código de barras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
            }
        }
    }
}

// MARK: - Pratos salvos

/// Linha de um prato salvo na lista de busca.
struct SavedMealRow: View {
    @Environment(AppStore.self) private var store
    var meal: SavedMeal

    var body: some View {
        let n = meal.totals(store.foodsById)
        HStack(spacing: 10) {
            Image(systemName: "fork.knife.circle.fill").font(.title2).foregroundStyle(MacroColor.carbs)
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.name).fitting(2, scale: 0.85)
                Text(meal.items.compactMap { store.foodsById[$0.foodId]?.shortName }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(formatNumber(n[.kcal] ?? 0)) kcal").monospacedDigit()
                MacroLine(n: n)
            }
            .fitting(1, scale: 0.7)
        }
    }
}

extension Food {
    /// Nome curto para listas ("Arroz, tipo 1, cozido" vira "Arroz").
    var shortName: String { name.split(separator: ",").first.map(String.init) ?? name }
}

/// Folha do prato (salvo ou sugerido): ajusta a quantidade de cada item, tira o que não comeu e registra tudo de uma vez.
struct SavedMealSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var savedMeal: SavedMeal
    var date: String
    @State var meal: Meal
    var onDone: () -> Void = {}

    @State private var scale: Double = 1
    /// Lote: registrar por porções ou pelos gramas prontos da balança.
    @State private var byWeight = false
    @State private var servingsCount: Double = 1
    @State private var cookedGramsText = ""
    @State private var skipped: Set<String> = []
    @State private var items: [SavedMealItem] = []
    @State private var loaded = false
    @State private var editing = false
    @State private var savingAsMeal: SavedMeal?

    private var stored: SavedMeal? { store.state.savedMeals[savedMeal.id] }
    private var batch: SavedMeal? { (stored ?? savedMeal).isBatch ? (stored ?? savedMeal) : nil }
    /// Multiplicador final dos itens crus.
    private var effectiveScale: Double {
        guard let b = batch else { return scale }
        if byWeight { return b.scale(forCookedGrams: QuantityParser.parse(cookedGramsText) ?? 0) }
        return b.scale(forServings: servingsCount)
    }
    private var isSuggestion: Bool { savedMeal.id == MealSuggestion.suggestedId }
    private var chosen: SavedMeal {
        var m = stored ?? savedMeal
        // Item cujo alimento não existe neste aparelho fica de fora (não registra "nada" no diário).
        m.items = items.filter { !skipped.contains($0.id) && store.foodsById[$0.foodId] != nil }
        return m
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    header.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
                Section {
                    Picker("Refeição", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                    if let b = batch {
                        Picker("Registrar por", selection: $byWeight) {
                            Text("Porções").tag(false)
                            Text("Gramas prontos").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if byWeight {
                            HStack {
                                TextField("Ex.: \(formatNumber(b.servingWeight))", text: $cookedGramsText).keyboardType(.decimalPad)
                                Text("g pronto (balança)").foregroundStyle(.secondary)
                            }
                        } else {
                            Stepper(value: $servingsCount, in: 0.5...20, step: 0.5) {
                                Text("\(formatNumber(servingsCount, digits: 1)) porção · \(formatNumber(servingsCount * b.servingWeight)) g prontos").monospacedDigit()
                            }
                        }
                    } else {
                        Picker("Quanto do prato", selection: $scale) {
                            Text("½").tag(0.5)
                            Text("1").tag(1.0)
                            Text("1½").tag(1.5)
                            Text("2").tag(2.0)
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text(batch == nil ? "Refeição e porções do prato" : "Refeição e quanto do lote")
                } footer: {
                    if let b = batch {
                        Text("Lote de \(formatNumber(b.finalWeight)) g prontos em \(b.servings ?? 1) porções (\(formatNumber(b.servingWeight, digits: 1)) g cada). Cada ingrediente entra no diário com o peso cru equivalente."
                             + ((b.cookedWeight ?? 0) > 0 ? "" : " Sem o peso pronto, o app usa a soma crua: edite o prato para informar."))
                    } else {
                        Text("Multiplica todos os itens de uma vez.")
                    }
                }
                Section {
                    ForEach($items) { $item in
                        let on = !skipped.contains(item.id)
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                if on { skipped.insert(item.id) } else { skipped.remove(item.id) }
                            } label: {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(on ? MacroColor.carbs : .secondary)
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 2)
                            if let food = store.foodsById[item.foodId] {
                                SavedMealItemRow(item: $item, food: food).opacity(on ? 1 : 0.45)
                            } else {
                                MissingFoodRow(grams: item.grams)
                            }
                        }
                    }
                } header: {
                    Text("Itens")
                } footer: {
                    Text("Mude a quantidade de um item só para hoje (ex.: 250 g de frango em vez de 200). Toque no círculo para deixar um item de fora.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .screenBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isSuggestion ? "Prato sugerido" : (stored ?? savedMeal).name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if stored != nil {
                        Button("Editar") { editing = true }
                    } else {
                        Button("Salvar prato") {
                            savingAsMeal = SavedMeal(name: "", items: items, meal: meal)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    store.logSavedMeal(chosen, date: date, meal: meal, scale: effectiveScale)
                    dismiss()
                    onDone()
                } label: {
                    Text("Adicionar \(chosen.items.count) itens em \(meal.label)").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .disabled(chosen.items.isEmpty || effectiveScale <= 0)
                .padding(Layout.margin)
            }
            .sheet(isPresented: $editing) {
                if let stored { SavedMealEditor(savedMeal: stored) }
            }
            .sheet(item: $savingAsMeal) { m in SavedMealEditor(savedMeal: m) }
            .onAppear {
                if !loaded { items = (stored ?? savedMeal).items; loaded = true }
            }
            .onChange(of: stored) { _, new in if let new { items = new.items } }
        }
    }

    private var header: some View {
        let n = chosen.totals(store.foodsById, scale: effectiveScale)
        let kcal = n[.kcal] ?? 0
        return VStack(spacing: 10) {
            if isSuggestion {
                Text(savedMeal.name).font(.headline).multilineTextAlignment(.center).fitting(2, scale: 0.8)
                let times = MealSuggestion.timesEaten(store.state.entries, meal: savedMeal, slot: savedMeal.meal ?? meal, today: DayKey.today)
                if times > 0 {
                    Text("Você comeu isso \(times) vezes nas últimas 4 semanas").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("\(formatNumber(kcal)) kcal").font(.largeTitle.weight(.bold)).monospacedDigit()
            HStack(spacing: Layout.gap) {
                macro("Proteína", n[.protein] ?? 0, MacroColor.protein)
                macro("Gordura", n[.fat] ?? 0, MacroColor.fat)
                macro("Carbo", n[.carbs] ?? 0, MacroColor.carbs)
            }
            if n[.sugars] != nil || n[.addedSugars] != nil {
                HStack(spacing: Layout.gap) {
                    macro("Açúcar natural", n.naturalSugar ?? 0, MacroColor.sugarNatural)
                    macro("Açúcar adicionado", n.addedSugar, MacroColor.sugar)
                }
            }
            Text(batch.map { (b: SavedMeal) -> String in "\(formatNumber(chosen.totalGrams * effectiveScale)) g crus · \(formatNumber(b.finalWeight * effectiveScale)) g prontos" }
                 ?? "\(formatNumber(chosen.totalGrams * effectiveScale)) g no total")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .glassCard()
    }

    private func macro(_ label: String, _ grams: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(formatNumber(grams)) g").font(.headline).monospacedDigit().foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Criar ou editar um prato salvo: nome, refeição e os alimentos com a medida de cada um.
struct SavedMealEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var savedMeal: SavedMeal
    var onSave: (SavedMeal) -> Void = { _ in }

    @State private var picking = false
    @State private var confirmDelete = false
    @State private var cookedText = ""

    private var exists: Bool { store.state.savedMeals[savedMeal.id] != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (ex.: Arroz, feijão e frango)", text: $savedMeal.name)
                    Picker("Refeição", selection: $savedMeal.meal) {
                        Text("Qualquer").tag(Meal?.none)
                        ForEach(Meal.allCases) { Text($0.label).tag(Meal?.some($0)) }
                    }
                } footer: {
                    Text("Os pratos da refeição escolhida aparecem primeiro na hora de adicionar.")
                }
                Section {
                    ForEach($savedMeal.items) { $item in
                        if let food = store.foodsById[item.foodId] {
                            SavedMealItemRow(item: $item, food: food)
                        } else {
                            MissingFoodRow(grams: item.grams, editing: true)
                        }
                    }
                    .onDelete { savedMeal.items.remove(atOffsets: $0) }
                    .onMove { savedMeal.items.move(fromOffsets: $0, toOffset: $1) }
                    Button { picking = true } label: { Label("Adicionar alimento", systemImage: "plus") }
                } header: {
                    Text("Alimentos")
                } footer: {
                    let n = savedMeal.totals(store.foodsById)
                    Text("Total: \(formatNumber(n[.kcal] ?? 0)) kcal · P \(formatNumber(n[.protein] ?? 0)) g · G \(formatNumber(n[.fat] ?? 0)) g · C \(formatNumber(n[.carbs] ?? 0)) g")
                        .monospacedDigit()
                }
                batchSection
                if exists {
                    Section {
                        Button("Apagar prato", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(exists ? "Editar prato" : "Novo prato")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        savedMeal.name = savedMeal.name.trimmingCharacters(in: .whitespaces)
                        store.saveMeal(savedMeal)
                        onSave(savedMeal)
                        dismiss()
                    }
                    .disabled(savedMeal.name.trimmingCharacters(in: .whitespaces).isEmpty || savedMeal.items.isEmpty)
                }
            }
            .sheet(isPresented: $picking) {
                FoodPickerSheet { food in
                    let p = FoodPortions.portions(for: food).first ?? .gram
                    if p.name == "g" {
                        savedMeal.items.append(SavedMealItem(foodId: food.id, grams: 100))
                    } else {
                        savedMeal.items.append(SavedMealItem(foodId: food.id, grams: p.grams, portion: p.name, quantity: 1))
                    }
                }
            }
            .onAppear {
                if cookedText.isEmpty, let w = savedMeal.cookedWeight, w > 0 { cookedText = formatNumber(w, digits: 0) }
            }
            .confirmationDialog("Apagar \(savedMeal.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Apagar", role: .destructive) {
                    store.deleteSavedMeal(savedMeal.id)
                    dismiss()
                }
            } message: {
                Text("O que já está no diário continua lá.")
            }
        }
    }
}

extension SavedMealEditor {
    /// Lote (marmitas): ingredientes crus + peso final pronto + porções. O app calcula por grama pronto.
    var batchSection: some View {
        Section {
            HStack {
                TextField("Peso pronto (opcional)", text: $cookedText)
                    .keyboardType(.decimalPad)
                    .onChange(of: cookedText) { _, t in
                        let v = QuantityParser.parse(t)
                        savedMeal.cookedWeight = (v ?? 0) > 0 ? v : nil
                    }
                Text("g pronto").foregroundStyle(.secondary)
            }
            Stepper(value: Binding(get: { savedMeal.servings ?? 1 }, set: { savedMeal.servings = $0 > 1 ? $0 : nil }), in: 1...50) {
                Text("Porções: \(savedMeal.servings ?? 1)").monospacedDigit()
            }
        } header: {
            Text("Lote (marmitas)")
        } footer: {
            let n = savedMeal.per100gCooked(store.foodsById)
            VStack(alignment: .leading, spacing: 4) {
                Text("Cozinhou em lote? Deixe os alimentos com o peso cru e informe o peso total depois de pronto (sem a panela ou a forma). Dá para editar depois, se assar em várias fornadas.")
                if savedMeal.isBatch {
                    Text("Porção pronta: \(formatNumber(savedMeal.servingWeight, digits: 1)) g · 100 g prontos: \(formatNumber(n[.kcal] ?? 0)) kcal, P \(formatNumber(n[.protein] ?? 0, digits: 1)) g")
                        .monospacedDigit()
                    if (savedMeal.cookedWeight ?? 0) <= 0 {
                        Text("Sem o peso pronto, o app usa a soma crua (\(formatNumber(savedMeal.totalGrams)) g).")
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
    }
}

/// Um alimento do prato: quantidade (aceita fração) e a medida.
struct SavedMealItemRow: View {
    @Binding var item: SavedMealItem
    var food: Food
    @State private var text = ""
    @State private var loaded = false

    /// As medidas do alimento e, se a do item não estiver entre elas (ex.: veio do diário), ela também.
    private var portions: [FoodPortion] {
        var list = FoodPortions.portions(for: food)
        if let name = item.portion, !list.contains(where: { $0.name == name }), let q = item.quantity, q > 0 {
            list.insert(FoodPortion(name, item.grams / q), at: 0)
        }
        return list
    }
    private var portion: FoodPortion {
        portions.first { $0.name == (item.portion ?? "g") } ?? .gram
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(food.name).fitting(2, scale: 0.85)
                Spacer(minLength: 8)
                let kcal = food.per100g.scaled(toGrams: item.grams)[.kcal] ?? 0
                Text("\(formatNumber(kcal)) kcal").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            MacroLine(n: food.per100g.scaled(toGrams: item.grams))
            HStack(spacing: 8) {
                TextField("1", text: $text)
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.center)
                    .frame(width: 64, height: 34)
                    .glassEffect(.regular, in: .capsule)
                    .onChange(of: text) { _, t in
                        // Só quando a pessoa digita: abrir o editor não recalcula as gramas guardadas.
                        guard loaded else { return }
                        if let q = QuantityParser.parse(t), q > 0 { apply(q, portion) }
                    }
                Menu {
                    ForEach(portions) { p in
                        Button(p.name == "g" ? "g" : "\(p.name) (\(formatNumber(p.grams)) g)") { switchTo(p) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(portion.name).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.subheadline)
                }
                Spacer(minLength: 4)
                if portion.name != "g" {
                    Text("\(formatNumber(item.grams)) g").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
        .onAppear {
            if text.isEmpty { text = formatNumber(item.quantity ?? item.grams, digits: 2) }
            DispatchQueue.main.async { loaded = true }
        }
    }

    private func apply(_ q: Double, _ p: FoodPortion) {
        item.grams = (q * p.grams * 10).rounded() / 10
        if p.name == "g" {
            item.portion = nil
            item.quantity = nil
        } else {
            item.portion = p.name
            item.quantity = q
        }
    }

    /// Troca a medida mantendo as gramas (100 g de arroz viram "4 colher de sopa", por exemplo).
    private func switchTo(_ p: FoodPortion) {
        let q = p.grams > 0 ? item.grams / p.grams : item.grams
        let rounded = p.name == "g" ? q.rounded() : (q * 4).rounded() / 4
        let value = max(rounded, p.name == "g" ? 1 : 0.25)
        apply(value, p)
        text = formatNumber(value, digits: 2)
    }
}

/// Busca simples para escolher um alimento (usada no editor de prato).
struct FoodPickerSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onPick: (Food) -> Void
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    let recent = Diary.recentFoodIds(store.state.entries, meal: nil).compactMap { store.foodsById[$0] }
                    if !recent.isEmpty { Section("Recentes") { ForEach(recent) { row($0) } } }
                    let favorites = store.state.favorites.compactMap { store.foodsById[$0] }
                    if !favorites.isEmpty { Section("Favoritos") { ForEach(favorites) { row($0) } } }
                } else {
                    Section("Resultados") {
                        ForEach(FoodSearch.search(store.allFoods, query: query).prefix(80)) { row($0) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .screenBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar alimento")
            .navigationTitle("Adicionar ao prato")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
            }
        }
    }

    private func row(_ food: Food) -> some View {
        Button {
            onPick(food)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name).fitting(2, scale: 0.85)
                    if let c = food.category { Text(c).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(formatNumber(food.per100g[.kcal] ?? 0)) kcal").monospacedDigit()
                    MacroLine(n: food.per100g, suffix: "/100 g")
                }
                .fitting(1, scale: 0.7)
            }
        }
        .tint(.primary)
    }
}

/// Item de prato cujo alimento não está neste aparelho (apagado, ou criado pelo Claude e ainda não sincronizado).
struct MissingFoodRow: View {
    var grams: Double
    var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Alimento não encontrado · \(formatNumber(grams)) g", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            Text(editing
                 ? "Foi apagado ou ainda não chegou da nuvem. Arraste para a esquerda para tirar do prato."
                 : "Fica de fora ao adicionar. Puxe para atualizar no Painel ou edite o prato para tirar.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
