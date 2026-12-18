import HeavyFactorCore
import SwiftUI

/// Chaves das configurações do treino (guardadas no aparelho).
enum WorkoutPrefs {
    static let defaultRest = "ws.defaultRest"
    static let firstWeekday = "ws.firstWeekday"
    static let warmupCalc = "ws.warmupCalc"
    static let keepAwake = "ws.keepAwake"
    static let plateCalc = "ws.plateCalc"
    static let rpe = "ws.rpe"
    static let livePR = "ws.livePR"
    static let restSound = "ws.restSound"
    static let restByType = "ws.restByType"
    static let restInRoutines = "ws.restInRoutines"
    static func restKey(_ c: TrainingMath.RestCategory) -> String { "ws.rest.\(c.rawValue)" }

    static func rest(_ c: TrainingMath.RestCategory) -> Int {
        UserDefaults.standard.object(forKey: restKey(c)) as? Int ?? c.suggested
    }

    /// Descanso de um exercício: pelo tipo (isolado, composto, composto grande) ou o padrão único.
    static func restSeconds(for ex: Exercise?) -> Int {
        guard bool(restByType, default: true), let ex else { return restSeconds }
        return rest(TrainingMath.restCategory(ex))
    }

    /// Ao começar uma rotina, troca o descanso salvo nela pelo do tipo de cada exercício (se a opção estiver ligada).
    static func applyRestByType(_ w: Workout, exercises: [String: Exercise]) -> Workout {
        guard bool(restByType, default: true), bool(restInRoutines, default: true) else { return w }
        var out = w
        for i in out.exercises.indices where out.exercises[i].restSec > 0 {
            if let ex = exercises[out.exercises[i].exerciseId] { out.exercises[i].restSec = rest(TrainingMath.restCategory(ex)) }
        }
        return out
    }

    static func bool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }

    static var restSeconds: Int { UserDefaults.standard.object(forKey: defaultRest) as? Int ?? 90 }

    /// Aplica o primeiro dia da semana nas contas do core (chamado ao abrir o app e ao mudar a opção).
    static func apply() {
        TrainingMath.firstWeekday = UserDefaults.standard.object(forKey: firstWeekday) as? Int ?? 2
    }
}

/// Configurações do treino, no estilo das do Hevy.
struct WorkoutSettingsView: View {
    @Environment(AppStore.self) private var store
    @AppStorage(WorkoutPrefs.defaultRest) private var defaultRest = 90
    @AppStorage(WorkoutPrefs.firstWeekday) private var firstWeekday = 2
    @AppStorage(WorkoutPrefs.warmupCalc) private var warmupCalc = false
    @AppStorage(WorkoutPrefs.keepAwake) private var keepAwake = false
    @AppStorage(WorkoutPrefs.plateCalc) private var plateCalc = true
    @AppStorage(WorkoutPrefs.rpe) private var rpe = true
    @AppStorage(WorkoutPrefs.livePR) private var livePR = true
    @AppStorage(WorkoutPrefs.restSound) private var restSound = true
    @AppStorage(WorkoutPrefs.restByType) private var restByType = true
    @AppStorage(WorkoutPrefs.restInRoutines) private var restInRoutines = true
    @AppStorage("ws.rest.isolated") private var restIsolated = TrainingMath.RestCategory.isolated.suggested
    @AppStorage("ws.rest.compound") private var restCompound = TrainingMath.RestCategory.compound.suggested
    @AppStorage("ws.rest.bigCompound") private var restBig = TrainingMath.RestCategory.bigCompound.suggested

    private func restPicker(_ title: String, _ hint: String, _ value: Binding<Int>, _ c: TrainingMath.RestCategory) -> some View {
        Picker(selection: value) {
            ForEach([45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300], id: \.self) { s in
                Text(s == c.suggested ? "\(restLabel(s)) (sugerido)" : restLabel(s)).tag(s)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("Descanso padrão", selection: $defaultRest) {
                    Text("Desligado").tag(0)
                    ForEach([30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { s in
                        Text(restLabel(s)).tag(s)
                    }
                }
                Picker("Primeiro dia da semana", selection: $firstWeekday) {
                    Text("Domingo").tag(1)
                    Text("Segunda-feira").tag(2)
                }
                .onChange(of: firstWeekday) { _, _ in
                    WorkoutPrefs.apply()
                    store.clearMemo()
                }
            } footer: {
                Text("O descanso padrão vale quando \"Descanso por tipo\" está desligado; cada exercício pode ter o seu. O primeiro dia da semana muda as contas semanais (séries por músculo, mapa da semana, sequência).")
            }
            Section {
                Toggle("Descanso por tipo de exercício", isOn: $restByType)
                if restByType {
                    restPicker("Isolados", "um músculo: rosca, extensora, elevação lateral", $restIsolated, .isolated)
                    restPicker("Compostos", "com auxiliares: supino, remada, puxada, desenvolvimento", $restCompound, .compound)
                    restPicker("Compostos grandes", "pernas e quadril: agachamento, terra, leg press, hack", $restBig, .bigCompound)
                    Toggle("Usar também nas rotinas", isOn: $restInRoutines)
                    if restIsolated != 90 || restCompound != 120 || restBig != 180 {
                        Button("Voltar ao sugerido (1:30 · 2:00 · 3:00)") {
                            restIsolated = 90; restCompound = 120; restBig = 180
                        }
                    }
                }
            } header: {
                Text("Descanso")
            } footer: {
                Text("Sugestão do app pelos estudos: descansar mais de 1 min rende mais hipertrofia, e acima de ~1:30 o ganho fica pequeno nos isolados (Singer et al., 2024). Nos compostos, 2 a 3 min deixam fazer mais repetições com a mesma carga (Grgic et al., 2017; Schoenfeld et al., 2016). Com \"Usar também nas rotinas\", ao começar uma rotina o descanso de cada exercício segue o tipo dele; dá para mudar exercício por exercício no treino.")
            }
            Section {
                Toggle("Calculadora de aquecimento", isOn: $warmupCalc)
            } footer: {
                Text("Ao começar uma rotina, o 1º exercício de cada grupo muscular ganha 2 séries de aquecimento: ~50% × 10 e ~75% × 5 da carga de trabalho (regra do seu guia).")
            }
            Section {
                Toggle("Manter a tela ligada no treino", isOn: $keepAwake)
            } footer: {
                Text("O iPhone não apaga a tela enquanto houver um treino em andamento.")
            }
            Section {
                Toggle("Calculadora de anilhas", isOn: $plateCalc)
            } footer: {
                Text("Mostra a calculadora no menu ⋯ de cada exercício: quais anilhas pôr em cada lado da barra.")
            }
            Section {
                Toggle("Registrar RPE", isOn: $rpe)
            } footer: {
                Text("RPE é o esforço percebido (6 a 10; 10 = falha). Com a opção ligada, aparece a coluna RPE ao lado das reps: toque e escolha (ex.: 8 = sobravam 2 reps).")
            }
            Section {
                Toggle("Aviso de recorde na hora", isOn: $livePR)
            } footer: {
                Text("Ao marcar ✓ numa série que bate um recorde (maior carga ou 1RM estimado), o app avisa na hora.")
            }
            Section {
                Toggle("Som no fim do descanso", isOn: $restSound)
            } footer: {
                Text("Toca o som da notificação quando o descanso termina com o app fechado. Desligado, o aviso chega em silêncio.")
            }
        }
        .navigationTitle("Configurações do treino")
        .navigationBarTitleDisplayMode(.inline)
    }
}
