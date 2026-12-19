import ActivityKit
import Foundation

/// Dados do treino em andamento na Dynamic Island e na tela bloqueada (Live Activity).
/// Usado pelo app (que inicia e atualiza) e pela extensão de widgets (que desenha).
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Exercício atual (o primeiro com série por fazer).
        var exerciseName: String
        /// "Série 2 de 4"
        var setLabel: String
        var completedSets: Int
        var totalSets: Int
        /// Descanso correndo: início e fim (para o contador e a barra).
        var restStart: Date?
        var restEnd: Date?
    }

    var workoutId: String
    var workoutName: String
    var startedAt: Date
}
