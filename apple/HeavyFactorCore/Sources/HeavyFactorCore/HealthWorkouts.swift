import Foundation

/// Quais treinos do app ainda precisam ir para o Apple Saúde.
///
/// Regras (iguais às do Hevy, que manda cada treino concluído para o Saúde):
/// - só treinos concluídos (com fim) e com duração de pelo menos 1 minuto;
/// - nunca os importados do Hevy (id "hevy-…"): o próprio Hevy já os mandou, e eles ficariam em dobro;
/// - nunca um que o app já mandou antes (`sent`), mesmo que a pessoa tenha apagado no Saúde;
/// - nunca um que o Saúde já tem (pelo id gravado no treino ou, nos gravados antes do id, pelo mesmo início).
public enum HealthWorkouts {
    /// Folga para achar no Saúde um treino gravado sem id (início igual, a menos de 2 min).
    public static let startTolerance: TimeInterval = 120

    public static func isImported(_ w: Workout) -> Bool { w.id.hasPrefix("hevy-") }

    public static func pending(_ workouts: [Workout], sent: Set<String>, inHealthIds: Set<String>,
                               inHealthStarts: [Date], since: Date? = nil) -> [Workout] {
        workouts.filter { w in
            guard let end = w.endDate, end.timeIntervalSince(w.startDate) >= 60 else { return false }
            if isImported(w) || sent.contains(w.id) || inHealthIds.contains(w.id) { return false }
            if let since, w.startDate < since { return false }
            return !inHealthStarts.contains { abs($0.timeIntervalSince(w.startDate)) < startTolerance }
        }
        .sorted { $0.startDate < $1.startDate }
    }
}
