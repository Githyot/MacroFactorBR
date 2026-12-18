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
    @AppStorage(WorkoutPrefs.rpe) private var rpe = false
    @AppStorage(WorkoutPrefs.livePR) private var livePR = true
    @AppStorage(WorkoutPrefs.restSound) private var restSound = true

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
                Text("O descanso padrão vale para exercícios novos no treino; cada exercício pode ter o seu. O primeiro dia da semana muda as contas semanais (séries por músculo, mapa da semana, sequência).")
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
                Text("RPE é o esforço percebido (6 a 10; 10 = falha). Com a opção ligada, toque no número da série para anotar o RPE.")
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
