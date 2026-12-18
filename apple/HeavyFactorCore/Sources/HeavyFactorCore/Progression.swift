import Foundation

/// Meta da próxima sessão de um exercício pela dupla progressão do guia do HP:
/// carga fixa em todas as séries; só sobe (o menor degrau) quando bate o topo da faixa em todas;
/// queda de 1–3 reps entre séries é normal; RPE 8–9 nos compostos e 9–10 na última série dos isoladores.
public struct ProgressionPlan: Equatable, Sendable {
    public enum Action: String, Sendable { case first, increase, keep, decrease }

    public var action: Action
    /// Carga para todas as séries (nil na primeira vez).
    public var weightKg: Double?
    /// Meta de repetições de cada série válida, na ordem.
    public var reps: [Int]
    public var range: (Int, Int)
    public var rpe: String
    public var reason: String
    /// Observações tiradas do histórico (queda grande de reps, carga subindo entre séries, estagnação).
    public var notes: [String]

    public static func == (a: Self, b: Self) -> Bool {
        a.action == b.action && a.weightKg == b.weightKg && a.reps == b.reps && a.range == b.range && a.reason == b.reason && a.notes == b.notes
    }

    /// "70 kg × 11 · 10 · 10"
    public var summary: String {
        let r = reps.map(String.init).joined(separator: " · ")
        guard let w = weightKg else { return "\(r) reps" }
        return "\(formatNumber(w, digits: 2)) kg × \(r)"
    }
}

extension TrainingMath {
    /// Composto (vários músculos) ou isolador, para a meta de RPE.
    public static func isCompound(_ ex: Exercise) -> Bool { ex.secondary.count >= 2 }

    /// Tipo do exercício para o descanso padrão.
    public enum RestCategory: String, CaseIterable, Sendable {
        /// Um músculo só (rosca, extensora, elevação lateral, panturrilha, abdômen).
        case isolated
        /// Vários músculos, com auxiliares (supino, remada, puxada, desenvolvimento).
        case compound
        /// Compostos de grupos grandes de perna e quadril (agachamento, terra, leg press, hack, elevação pélvica).
        case bigCompound

        /// Sugestão do app (s), pela literatura: Schoenfeld 2016, Grgic 2017, Singer 2024.
        public var suggested: Int {
            switch self {
            case .isolated: 90
            case .compound: 120
            case .bigCompound: 180
            }
        }
    }

    public static func restCategory(_ ex: Exercise) -> RestCategory {
        if [.abdomen, .panturrilha, .antebraco, .cardio].contains(ex.primary) { return .isolated }
        guard isCompound(ex) else { return .isolated }
        let legs: Set<Muscle> = [.quadriceps, .posteriores, .gluteos, .lombar]
        return legs.contains(ex.primary) ? .bigCompound : .compound
    }

    /// Planeja a próxima sessão a partir do histórico (treinos concluídos antes de `before`).
    public static func plan(_ ex: Exercise, history: [Workout], setCount: Int, repRange: (Int, Int) = (8, 12),
                            before: String? = nil) -> ProgressionPlan {
        let (lo, hi) = repRange
        let n = max(1, setCount)
        let rpe = isCompound(ex) ? "RPE 8–9 (sobram 1–2 reps)" : "RPE 9–10 na última série (até a falha)"
        let sessions = ExerciseStats.sessions(history, exerciseId: ex.id)
            .filter { before == nil || ISODate.string($0.date) < before! }
            .map { $0.sets.filter { $0.type != .warmup && ($0.weightKg ?? 0) > 0 && ($0.reps ?? 0) > 0 } }
            .filter { !$0.isEmpty }
        guard let last = sessions.first else {
            return ProgressionPlan(action: .first, weightKg: nil, reps: Array(repeating: hi - 2, count: n), range: repRange, rpe: rpe,
                                   reason: "Primeira vez: escolha uma carga em que você faça ~\(hi - 2) reps com 1–2 de sobra e repita a mesma carga em todas as séries.",
                                   notes: [])
        }
        let step = weightStep(ex)
        let top = last.compactMap(\.weightKg).max()!
        let atTop = last.filter { $0.weightKg == top }.map { $0.reps! }
        var notes: [String] = []

        if last.contains(where: { ($0.weightKg ?? 0) < top }) {
            notes.append("Da última vez a carga mudou entre as séries. Na dupla progressão, use \(formatNumber(top, digits: 2)) kg em todas (as leves contam como aquecimento).")
        }
        if zip(atTop, atTop.dropFirst()).contains(where: { $0 - $1 > 3 }) {
            notes.append("As reps caíram mais de 3 entre as séries: descanse o timer inteiro ou deixe 1 rep a mais na reserva na série anterior.")
        }
        // Estagnação: 3 sessões na mesma carga sem somar reps.
        if sessions.count >= 3 {
            let tops = sessions.prefix(3).map { s in (s.compactMap(\.weightKg).max()!, s) }
            if tops.allSatisfy({ $0.0 == top }) {
                let totals = tops.map { t in t.1.filter { $0.weightKg == t.0 }.reduce(0) { $0 + $1.reps! } }
                if totals[0] <= totals[2] {
                    notes.append("3 treinos seguidos sem evoluir nesta carga. Confira sono, comida e descanso; se continuar, baixe ~10% e reconstrua.")
                }
            }
        }

        // Subir: todas as séries na carga de trabalho bateram o topo da faixa.
        if atTop.count >= n, atTop.allSatisfy({ $0 >= hi }) {
            let w = ((top + step) * 4).rounded() / 4
            return ProgressionPlan(action: .increase, weightKg: w, reps: Array(repeating: lo, count: n), range: repRange, rpe: rpe,
                                   reason: "Você bateu \(hi) reps em todas as séries com \(formatNumber(top, digits: 2)) kg. Suba para \(formatNumber(w, digits: 2)) kg (o menor degrau) e busque \(lo)+ em todas.",
                                   notes: notes)
        }
        // Pesado demais: a primeira série já ficou abaixo da faixa.
        if let first = atTop.first, first < lo {
            let w = max(step, ((top - step) * 4).rounded() / 4)
            return ProgressionPlan(action: .decrease, weightKg: w, reps: Array(repeating: lo, count: n), range: repRange, rpe: rpe,
                                   reason: "Com \(formatNumber(top, digits: 2)) kg a 1ª série ficou em \(first) reps, abaixo de \(lo). Baixe para \(formatNumber(w, digits: 2)) kg e reconstrua até \(hi).",
                                   notes: notes)
        }
        // Manter a carga e somar 1 rep por série (sem passar do topo; queda máxima de 3 entre séries).
        var targets: [Int] = []
        for i in 0..<n {
            let base = i < atTop.count ? atTop[i] : (atTop.last ?? lo)
            var t = min(hi, max(lo, base + 1))
            if let prev = targets.last { t = min(t, prev); t = max(t, prev - 3, lo) }
            targets.append(t)
        }
        let missing = targets.enumerated().filter { $0.element < hi }.count
        return ProgressionPlan(action: .keep, weightKg: top, reps: targets, range: repRange, rpe: rpe,
                               reason: "Mantenha \(formatNumber(top, digits: 2)) kg em todas e some 1 rep por série. Faltam \(missing) série\(missing == 1 ? "" : "s") chegar a \(hi) para subir a carga.",
                               notes: notes)
    }
}
