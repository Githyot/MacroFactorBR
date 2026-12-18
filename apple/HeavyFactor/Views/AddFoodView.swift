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

    var id: String {
        switch self {
        case .scanner: "scanner"
        case let .editor(d, _, _): "editor-\(d.barcode ?? d.name)"
        case let .portion(f): "portion-\(f.id)"
        }
    }
}

/// Lista de busca reaproveitada pela aba Adicionar e pelo "+" de cada refeição no Diário.
struct FoodSearchList: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var date: String
    var meal: Meal
    var dismissOnAdd: Bool
    var mealPicker: Binding<Meal>?

    @State private var query = ""
    @State private var route: AddRoute?
    @State private var lookingUp: String?
    @State private var message: String?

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
                        Text("Buscando \(lookingUp) na Open Food Facts…").font(.subheadline).fitting(2)
                    }
                }
                if let message {
                    Text(message).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .listRowSeparator(.hidden)

            if query.isEmpty {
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
                Section("Resultados") {
                    ForEach(FoodSearch.search(store.allFoods, query: query).prefix(80)) { row($0) }
                }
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
                    Text([food.brand, food.category].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(formatNumber(food.per100g[.kcal] ?? 0)) kcal").monospacedDigit()
                    Text("P \(formatNumber(food.per100g[.protein] ?? 0, digits: 1)) g / 100 g")
                        .font(.caption2).foregroundStyle(MacroColor.protein)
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

    /// Código lido: primeiro os alimentos já cadastrados, depois a Open Food Facts, por fim a foto da tabela.
    private func handle(code: String) async {
        message = nil
        if let food = store.food(barcode: code) {
            route = .portion(food)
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
