import HeavyFactorCore
import SwiftUI

private func brDate(_ key: String) -> String {
    let p = key.split(separator: "-")
    return p.count == 3 ? "\(p[2])/\(p[1])" : key
}

private func pct(_ v: Double) -> String {
    "\(v > 0 ? "▲" : v < 0 ? "▼" : "=") \(formatNumber(abs(v), digits: 1))%"
}

private func pctColor(_ v: Double) -> Color { v > 0 ? .red : v < 0 ? .green : .secondary }

/// Lista de compras da semana: pratos × vezes em peso cru, por seção do mercado, com preços e histórico.
struct ShoppingListView: View {
    @Environment(AppStore.self) private var store
    @State private var tab: Tab = .list
    @State private var editing: ShoppingListItem?
    @State private var confirmClose = false

    enum Tab: String, CaseIterable, Identifiable {
        case list = "Lista", plan = "Pratos da semana", prices = "Preços"
        var id: String { rawValue }
    }

    var body: some View {
        List {
            Section {
                Picker("Tela", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            switch tab {
            case .list: listContent
            case .plan: ShoppingPlanSection(onGenerated: { tab = .list })
            case .prices: pricesContent
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Lista de compras")
        .onAppear { if store.state.shoppingList?.items.isEmpty ?? true { tab = .plan } }
        .sheet(item: $editing) { item in ShoppingItemEditor(item: item) }
        .confirmationDialog("Concluir a compra?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Concluir e guardar no histórico") { store.closeShoppingWeek() }
        } message: {
            Text("A semana vai para o histórico com os preços que você anotou, e a lista fica vazia para a próxima (o plano de pratos continua).")
        }
    }

    // MARK: Lista

    @ViewBuilder private var listContent: some View {
        let list = store.state.shoppingList
        let items = Array((list?.items ?? [:]).values)
        if let list, !items.isEmpty {
            let done = items.filter(\.checked).count
            let total = Shopping.total(items)
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Semana de \(brDate(list.startDate))").font(.headline)
                        Spacer()
                        Text("\(done) de \(items.count)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(done), total: Double(max(1, items.count))).tint(MacroColor.carbs)
                    Text(total > 0 ? "Gasto anotado: \(Shopping.formatBrl(total))" : "Toque num item para anotar o preço pago.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            ForEach(Shopping.grouped(list)) { g in
                Section("\(g.category.emoji) \(g.category.label)") {
                    ForEach(g.items) { it in row(it) }
                }
            }
            Section {
                Button("Adicionar item", systemImage: "plus") {
                    editing = ShoppingListItem(name: "", amount: 1, unit: .un, category: .other, manual: true)
                }
                Button("Concluir compra da semana", systemImage: "cart.badge.checkmark") { confirmClose = true }
                if done > 0 {
                    Button("Desmarcar tudo", systemImage: "arrow.uturn.backward") { store.uncheckAllShopping() }
                }
            }
        } else {
            Section {
                Text("Escolha os pratos da semana para gerar a lista, ou adicione itens à mão.").foregroundStyle(.secondary)
                Button("Escolher os pratos", systemImage: "fork.knife") { tab = .plan }
                Button("Adicionar item", systemImage: "plus") {
                    editing = ShoppingListItem(name: "", amount: 1, unit: .un, category: .other, manual: true)
                }
            }
        }
    }

    private func row(_ it: ShoppingListItem) -> some View {
        let up = Shopping.unitPrice(it)
        let change = Shopping.priceChange(store.state.shoppingHistory, item: it)
        let sub = [Shopping.formatAmount(it.amount, it.unit),
                   it.cookedGrams.map { "pronto: \(Int($0)) g" },
                   up.map { "\(Shopping.formatBrl($0.value))/\($0.per)" }].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 12) {
            Button {
                var c = it
                c.checked.toggle()
                store.saveShoppingItem(c)
            } label: {
                Image(systemName: it.checked ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(it.checked ? MacroColor.carbs : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(it.checked ? "Desmarcar \(it.name)" : "Marcar \(it.name)")
            Button { editing = it } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.name).strikethrough(it.checked).foregroundStyle(it.checked ? .secondary : .primary).fitting(2, scale: 0.85)
                        Text(sub).font(.caption).foregroundStyle(.secondary).fitting(2, scale: 0.8)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(it.priceBrl.map(Shopping.formatBrl) ?? "R$ –").monospacedDigit()
                            .foregroundStyle(it.priceBrl == nil ? .secondary : .primary)
                        if let change {
                            Text(pct(change.changePct)).font(.caption2).foregroundStyle(pctColor(change.changePct))
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .swipeActions {
            Button(role: .destructive) { store.removeShoppingItem(it.id) } label: { Label("Tirar", systemImage: "trash") }
        }
    }

    // MARK: Preços

    @ViewBuilder private var pricesContent: some View {
        let history = store.state.shoppingHistory
        let weeks = history.sorted { $0.startDate > $1.startDate }
        if weeks.isEmpty {
            Section {
                Text("Anote o preço de cada item na lista e toque em “Concluir compra da semana”. As semanas ficam guardadas aqui para comparar.")
                    .foregroundStyle(.secondary)
            }
        } else {
            let paid = weeks.filter { $0.totalBrl > 0 }
            Section("Gasto por semana") {
                if !paid.isEmpty {
                    Text("Média: \(Shopping.formatBrl(paid.reduce(0) { $0 + $1.totalBrl } / Double(paid.count))) por semana")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(Array(weeks.enumerated()), id: \.element.id) { i, w in
                    let prev = i + 1 < weeks.count ? weeks[i + 1] : nil
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Semana de \(brDate(w.startDate))")
                            if let prev, prev.totalBrl > 0, w.totalBrl > 0 {
                                let d = ((w.totalBrl - prev.totalBrl) / prev.totalBrl * 1000).rounded() / 10
                                Text("\(w.items.count) itens · \(pct(d)) vs. anterior").font(.caption).foregroundStyle(pctColor(d))
                            } else {
                                Text("\(w.items.count) itens").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(w.totalBrl > 0 ? Shopping.formatBrl(w.totalBrl) : "–").monospacedDigit().font(.body.weight(.semibold))
                    }
                    .swipeActions {
                        Button(role: .destructive) { store.deleteShoppingWeek(w.id) } label: { Label("Apagar", systemImage: "trash") }
                    }
                }
            }
            let names = Dictionary(history.flatMap(\.items).filter { $0.priceBrl != nil }.map { (Shopping.key($0.name), $0.name) },
                                   uniquingKeysWith: { a, _ in a })
            let rows = names.values.map { PriceRow(name: $0, points: Shopping.priceHistory(history, name: $0)) }
                .filter { !$0.points.isEmpty }
                .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
            if !rows.isEmpty {
                Section("Preço por item") {
                    ForEach(rows) { r in
                        let name = r.name, points = r.points
                        let last = points[points.count - 1]
                        let prev = points.count > 1 ? points[points.count - 2] : nil
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).fitting(2, scale: 0.85)
                                Text(points.suffix(4).map { "\(brDate($0.date)) \(Shopping.formatBrl($0.unitPrice.value))" }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).fitting(2, scale: 0.8)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(Shopping.formatBrl(last.unitPrice.value))/\(last.unitPrice.per)").monospacedDigit()
                                if let prev, prev.unitPrice.per == last.unitPrice.per, prev.unitPrice.value > 0 {
                                    let d = ((last.unitPrice.value - prev.unitPrice.value) / prev.unitPrice.value * 1000).rounded() / 10
                                    Text(pct(d)).font(.caption2).foregroundStyle(pctColor(d))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct PriceRow: Identifiable {
    var name: String
    var points: [Shopping.PricePoint]
    var id: String { name }
}

/// Pratos salvos com quantas vezes cada um entra na semana.
private struct ShoppingPlanSection: View {
    @Environment(AppStore.self) private var store
    var onGenerated: () -> Void
    @State private var times: [String: Int] = [:]
    @State private var loaded = false

    var body: some View {
        let meals = SavedMeal.sorted(Array(store.state.savedMeals.values), for: nil)
        let hasItems = !(store.state.shoppingList?.items.isEmpty ?? true)
        Section {
            Text("Escolha quantas vezes vai comer cada prato nesta semana. A lista soma tudo em peso cru, que é como você compra (arroz cozido vira arroz cru, frango grelhado vira frango cru…).")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            times = Dictionary((store.state.shoppingList?.plan ?? []).map { ($0.mealId, $0.times) }, uniquingKeysWith: { a, _ in a })
        }
        Section("Pratos") {
            if meals.isEmpty {
                Text("Você ainda não tem pratos salvos. Monte uma refeição no diário e salve como prato para usar aqui.").foregroundStyle(.secondary)
            }
            ForEach(meals) { m in
                Stepper(value: Binding(get: { times[m.id] ?? 0 }, set: { times[m.id] = $0 }), in: 0...21) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.name).fitting(1, scale: 0.85)
                        Text("\(times[m.id] ?? 0)× na semana").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
        }
        Section {
            Button(hasItems ? "Atualizar a lista" : "Gerar lista de compras", systemImage: "cart") {
                let plan = meals.compactMap { m in (times[m.id] ?? 0) > 0 ? ShoppingPlanMeal(mealId: m.id, times: times[m.id]!) : nil }
                store.generateShoppingList(plan: plan)
                onGenerated()
            }
            .disabled(!times.values.contains { $0 > 0 })
        } footer: {
            if hasItems { Text("Atualizar mantém o que você já marcou, os preços e os itens que adicionou à mão.") }
        }
    }
}

/// Editar um item: preço pago, quantidade, unidade e seção (ou criar um item avulso).
private struct ShoppingItemEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var item: ShoppingListItem
    @State private var price: Double?
    @State private var amount: Double?
    @State private var touchedCategory = false

    private var isNew: Bool { store.state.shoppingList?.items[item.id] == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (ex.: sal, papel-toalha)", text: $item.name)
                        .onChange(of: item.name) { _, n in
                            if isNew, !touchedCategory { item.category = Shopping.category(n) }
                        }
                    DecimalField(title: "Preço pago (total)", value: $price, unit: "R$")
                    DecimalField(title: "Quantidade", value: $amount, unit: item.unit.rawValue)
                    Picker("Unidade", selection: $item.unit) {
                        ForEach(ShoppingUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Seção", selection: Binding(get: { item.category }, set: { item.category = $0; touchedCategory = true })) {
                        ForEach(ShoppingCategory.allCases, id: \.self) { Text("\($0.emoji) \($0.label)").tag($0) }
                    }
                } footer: {
                    if let c = item.cookedGrams { Text("No plano: \(Int(c)) g pronto, convertido para cru.") }
                }
                if !isNew {
                    Section {
                        Button("Tirar da lista", role: .destructive) {
                            store.removeShoppingItem(item.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Novo item" : "Item")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                price = item.priceBrl
                amount = item.amount
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        var out = item
                        out.name = item.name.trimmingCharacters(in: .whitespaces)
                        out.priceBrl = price.flatMap { $0 > 0 ? ($0 * 100).rounded() / 100 : nil }
                        if let amount, amount > 0 { out.amount = amount }
                        store.saveShoppingItem(out)
                        dismiss()
                    }
                    .disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
