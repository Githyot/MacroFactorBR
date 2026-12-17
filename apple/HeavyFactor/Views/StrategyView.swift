import HeavyFactorCore
import SwiftUI

/// Estratégia: objetivo, ritmo, proteína e a explicação de cada número da meta.
struct StrategyView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                if let p = store.profile, let t = store.targets {
                    VStack(alignment: .leading, spacing: Layout.gap) {
                        targetsGrid(t)
                        goalCard(p)
                        adaptiveCard
                        explanation(t, p)
                    }
                    .padding(Layout.margin)
                }
            }
            .screenBackground()
            .navigationTitle("Estratégia")
        }
    }

    private func targetsGrid(_ t: Targets) -> some View {
        AdaptiveGrid(minColumnWidth: 140) {
            StatTile(title: "Calorias", value: "\(formatNumber(Double(t.kcal)))", detail: "kcal por dia", symbol: "flame", color: MacroColor.kcal)
            StatTile(title: "Proteína", value: "\(t.protein) g", detail: "\(t.proteinPerMeal) g por refeição", symbol: "bolt.heart", color: MacroColor.protein)
            StatTile(title: "Carboidrato", value: "\(t.carbs) g", detail: "o restante das calorias", symbol: "leaf", color: MacroColor.carbs)
            StatTile(title: "Gordura", value: "\(t.fat) g", detail: "mínimo 0,6 g/kg", symbol: "drop", color: MacroColor.fat)
        }
    }

    private func goalCard(_ profile: Profile) -> some View {
        var p = profile
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Objetivo")
            Picker("Objetivo", selection: Binding(get: { profile.goal }, set: { p.goal = $0; store.saveProfile(p) })) {
                ForEach(Goal.allCases, id: \.self) { Text($0 == .bulk ? "Massa" : $0 == .cut ? "Definição" : "Recomp.").tag($0) }
            }
            .pickerStyle(.segmented)
            Text(profile.goal.description).font(.footnote).foregroundStyle(.secondary)

            if profile.goal == .bulk {
                Picker("Nível de treino", selection: Binding(get: { profile.trainingLevel }, set: { p.trainingLevel = $0; store.saveProfile(p) })) {
                    ForEach(TrainingLevel.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }

            Divider()
            HStack {
                Text("Proteína").fitting()
                Spacer(minLength: 8)
                Text("\(formatNumber(profile.proteinPerKg, digits: 1)) g/kg").monospacedDigit().bold()
                Stepper("", value: Binding(get: { profile.proteinPerKg }, set: { p.proteinPerKg = $0; store.saveProfile(p) }),
                        in: 1.6...3.0, step: 0.1)
                    .labelsHidden()
            }
            Toggle("Ciclo de carboidrato (mais nos dias de treino)",
                   isOn: Binding(get: { profile.carbCycling }, set: { p.carbCycling = $0; store.saveProfile(p) }))
            if profile.carbCycling {
                Stepper("Treinos por semana: \(profile.trainingDays)",
                        value: Binding(get: { profile.trainingDays }, set: { p.trainingDays = $0; store.saveProfile(p) }), in: 1...6)
            }
        }
        .glassCard()
    }

    private var adaptiveCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Gasto adaptativo")
            switch store.adaptive {
            case let .ok(tdee, weekly, avg, days):
                Text("Pelos últimos \(days) dias registrados (média \(formatNumber(Double(avg))) kcal) e pela tendência do peso (\(weekly >= 0 ? "+" : "")\(formatNumber(weekly * 1000)) g/semana), seu gasto real é \(formatNumber(Double(tdee))) kcal. As metas já usam esse valor.")
                    .font(.subheadline)
            case let .insufficient(days, weighIns):
                Text("Para calcular seu gasto real o app precisa de \(WeightMath.minLoggedDays) dias com o diário completo e \(WeightMath.minWeighIns) pesagens nas últimas 4 semanas. Agora: \(days) dias e \(weighIns) pesagens. Com o Apple Saúde ligado as pesagens entram sozinhas.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private func explanation(_ t: Targets, _ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "De onde vêm os números")
            ForEach(t.explanation(for: p), id: \.self) { line in
                Label { Text(line).font(.subheadline) } icon: { Image(systemName: "checkmark.circle").foregroundStyle(.secondary) }
            }
        }
        .glassCard()
    }
}
