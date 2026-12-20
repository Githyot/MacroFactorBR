import Foundation

/// Números de um exercício ao longo do tempo (tela do exercício, no estilo dos apps de treino).
public enum ExerciseStats {
    /// Uma vez em que o exercício foi feito.
    public struct Session: Identifiable, Sendable {
        public var id: String { workoutId + "-" + String(blockIndex) }
        public var workoutId: String
        public var workoutName: String
        public var date: Date
        public var blockIndex: Int
        public var sets: [WorkoutSet]

        var working: [WorkoutSet] { sets.filter(\.isWorking) }
        public var heaviestKg: Double { working.map { $0.weightKg ?? 0 }.max() ?? 0 }
        public var best1RM: Double { working.map { TrainingMath.estimate1RM(weightKg: $0.weightKg ?? 0, reps: $0.reps ?? 0) }.max() ?? 0 }
        public var bestSetVolume: Double { working.map(\.volume).max() ?? 0 }
        public var volume: Double { working.reduce(0) { $0 + $1.volume } }
        public var totalReps: Int { working.reduce(0) { $0 + ($1.reps ?? 0) } }
    }

    public enum Metric: String, CaseIterable, Identifiable, Sendable {
        case heaviest, oneRM, bestSet, sessionVolume, totalReps
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .heaviest: "Maior carga"
            case .oneRM: "1RM estimado"
            case .bestSet: "Melhor série"
            case .sessionVolume: "Volume da sessão"
            case .totalReps: "Total de reps"
            }
        }
        public var unit: String { self == .totalReps ? "reps" : "kg" }

        public func value(_ s: Session) -> Double {
            switch self {
            case .heaviest: s.heaviestKg
            case .oneRM: s.best1RM
            case .bestSet: s.bestSetVolume
            case .sessionVolume: s.volume
            case .totalReps: Double(s.totalReps)
            }
        }
    }

    /// Sessões concluídas do exercício, mais recente primeiro.
    public static func sessions(_ history: [Workout], exerciseId: String) -> [Session] {
        var out: [Session] = []
        for w in history where w.endedAt != nil {
            for (i, e) in w.exercises.enumerated() where e.exerciseId == exerciseId {
                guard e.sets.contains(where: \.done) else { continue }
                out.append(Session(workoutId: w.id, workoutName: w.name, date: w.startDate, blockIndex: i, sets: e.sets.filter(\.done)))
            }
        }
        return out.sorted { $0.date > $1.date }
    }

    public struct Records: Sendable {
        public var heaviestKg: Double = 0
        public var best1RM: Double = 0
        /// A série com maior carga × reps, mostrada como "200 kg × 15".
        public var bestSet: WorkoutSet?
        public var bestSessionVolume: Double = 0
        public var mostReps = 0
    }

    public static func records(_ sessions: [Session]) -> Records {
        var r = Records()
        let ok = TrainingMath.plausibility(sessions.flatMap(\.sets))
        for s in sessions {
            let working = s.working.filter(ok)
            r.heaviestKg = max(r.heaviestKg, working.map { $0.weightKg ?? 0 }.max() ?? 0)
            r.best1RM = max(r.best1RM, working.map { TrainingMath.estimate1RM(weightKg: $0.weightKg ?? 0, reps: $0.reps ?? 0) }.max() ?? 0)
            r.bestSessionVolume = max(r.bestSessionVolume, working.reduce(0) { $0 + $1.volume })
            for set in working {
                r.mostReps = max(r.mostReps, set.reps ?? 0)
                if set.volume > (r.bestSet?.volume ?? 0) { r.bestSet = set }
            }
        }
        return r
    }

    /// Maior carga feita com exatamente N repetições (1 a `maxReps`).
    public static func repRecords(_ sessions: [Session], maxReps: Int = 15) -> [(reps: Int, kg: Double)] {
        var best: [Int: Double] = [:]
        let ok = TrainingMath.plausibility(sessions.flatMap(\.sets))
        for s in sessions {
            for set in s.working where ok(set) {
                guard let r = set.reps, r >= 1, r <= maxReps, let kg = set.weightKg, kg > 0 else { continue }
                best[r] = max(best[r] ?? 0, kg)
            }
        }
        return best.keys.sorted().map { ($0, best[$0]!) }
    }
}

extension TrainingLibrary {
    /// Passo a passo do Free Exercise DB (em inglês; o app traduz no aparelho).
    public static let instructions: [String: [String]] = {
        guard let url = Bundle.module.url(forResource: "exercise-instructions", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [String]].self, from: data)) ?? [:]
    }()
}
