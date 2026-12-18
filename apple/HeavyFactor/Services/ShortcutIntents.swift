import AppIntents
import Foundation
import HeavyFactorCore

/// Ações para o app Atalhos. Servem de ponte com o Apple Saúde quando o app foi instalado
/// por fora da App Store (AltStore) e o iPhone não libera o HealthKit: uma automação do Atalhos
/// lê a pesagem no Saúde e entrega aqui.
struct LogWeightIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar peso"
    static let description = IntentDescription("Registra uma pesagem no HeavyFactor e recalcula as metas. Use com \"Encontrar Amostras de Saúde\" para copiar o peso do Apple Saúde.")
    static let openAppWhenRun = false

    @Parameter(title: "Peso (kg)", inclusiveRange: (20, 400))
    var kg: Double

    @Parameter(title: "Data")
    var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar \(\.$kg) kg em \(\.$date)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.shared
        let day = DayKey.from(date ?? .now)
        let value = (kg * 10).rounded() / 10
        store.mergeHealthWeights([WeightEntry(date: day, kg: value, source: .health)])
        store.update { $0.lastHealthSync = .now }
        return .result(dialog: "Peso registrado: \(formatNumber(value, digits: 1)) kg")
    }
}

struct LogBodyFatIntent: AppIntent {
    static let title: LocalizedStringResource = "Registrar % de gordura"
    static let description = IntentDescription("Registra o percentual de gordura corporal (ex.: de uma balança de bioimpedância).")
    static let openAppWhenRun = false

    @Parameter(title: "Gordura (%)", inclusiveRange: (0.01, 70))
    var pct: Double

    @Parameter(title: "Data")
    var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Registrar \(\.$pct)% de gordura em \(\.$date)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // O Saúde entrega a fração (0,24); a pessoa pode digitar 24.
        let value = ((pct < 1 ? pct * 100 : pct) * 10).rounded() / 10
        AppStore.shared.mergeHealthBodyFat([BodyFatReading(date: DayKey.from(date ?? .now), pct: value, source: .health)])
        return .result(dialog: "Gordura registrada: \(formatNumber(value, digits: 1))%")
    }
}

struct HeavyFactorShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogWeightIntent(), phrases: ["Registrar peso no \(.applicationName)"],
                    shortTitle: "Registrar peso", systemImageName: "scalemass")
        AppShortcut(intent: LogBodyFatIntent(), phrases: ["Registrar gordura no \(.applicationName)"],
                    shortTitle: "Registrar gordura", systemImageName: "percent")
    }
}
