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

/// Quantidade e refeição antes de lançar no diário, com prévia dos macros numa grade.
struct PortionSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var food: Food
    var date: String
    @State var meal: Meal
    var existing: DiaryEntry?
    var onDone: () -> Void = {}

    @State private var grams: Double?

    init(food: Food, date: String, meal: Meal, existing: DiaryEntry? = nil, onDone: @escaping () -> Void = {}) {
        self.food = food
        self.date = date
        _meal = State(initialValue: meal)
        self.existing = existing
        self.onDone = onDone
        _grams = State(initialValue: existing?.grams ?? food.servingGrams ?? 100)
    }

    private var quick: [(String, Double)] {
        var out: [(String, Double)] = [("50 g", 50), ("100 g", 100), ("150 g", 150), ("200 g", 200)]
        if let s = food.servingGrams, s > 0 {
            let name = food.servingDescription ?? "porção"
            out = [("½ \(name)", s / 2), ("1 \(name)", s), ("2 \(name)", s * 2)] + out.prefix(3)
        }
        return out
    }

    var body: some View {
        let n = food.per100g.scaled(toGrams: grams ?? 0)
        NavigationStack {
            Form {
                Section {
                    Grid(horizontalSpacing: Layout.gap, verticalSpacing: Layout.gap) {
                        GridRow {
                            nutrient("kcal", n[.kcal], MacroColor.kcal)
                            nutrient("Proteína", n[.protein], MacroColor.protein)
                        }
                        GridRow {
                            nutrient("Carbo", n[.carbs], MacroColor.carbs)
                            nutrient("Gordura", n[.fat], MacroColor.fat)
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section("Quantidade") {
                    DecimalField(title: "Gramas", value: $grams, unit: "g")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                        ForEach(quick, id: \.0) { label, g in
                            Button(label) { grams = g }
                                .buttonStyle(.glass)
                                .fitting(1, scale: 0.6)
                        }
                    }
                    .padding(.vertical, 4)
                    Picker("Refeição", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section("Detalhes por \(formatNumber(grams ?? 0)) g") {
                    ForEach(NutrientKey.allCases.filter { n[$0] != nil && $0 != .kcal }, id: \.self) { key in
                        LabeledContent(key.label, value: formatAmount(n[key], unit: key.unit))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(food.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existing == nil ? "Adicionar" : "Salvar", systemImage: "checkmark") {
                        guard let g = grams, g > 0 else { return }
                        if var e = existing {
                            e.grams = g
                            e.meal = meal
                            e.note = nil
                            store.updateEntry(e)
                        } else {
                            store.addEntry(date: date, meal: meal, foodId: food.id, grams: g)
                        }
                        dismiss()
                        onDone()
                    }
                    .disabled((grams ?? 0) <= 0)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func nutrient(_ title: String, _ value: Double?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text(formatNumber(value ?? 0, digits: title == "kcal" ? 0 : 1)).font(.title2.weight(.bold)).monospacedDigit()
        }
        .fitting(1, scale: 0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassEffect(.regular.tint(color.opacity(0.15)), in: .rect(cornerRadius: Layout.innerCorner))
    }
}
