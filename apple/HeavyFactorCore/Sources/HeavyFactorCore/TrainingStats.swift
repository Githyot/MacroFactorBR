import Foundation

/// Estatísticas avançadas do treino (no estilo das do Hevy): séries por músculo ao longo do tempo,
/// distribuição por grupo (atual × anterior), exercícios mais feitos e relatório mensal.
public enum TrainingStats {
    /// Grupos do gráfico de radar.
    public enum Group: String, CaseIterable, Sendable, Identifiable {
        case costas, peito, core, ombros, bracos, pernas
        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .costas: "Costas"
            case .peito: "Peito"
            case .core: "Core"
            case .ombros: "Ombros"
            case .bracos: "Braços"
            case .pernas: "Pernas"
            }
        }
    }

    public static func group(_ m: Muscle) -> Group? {
        switch m {
        case .peito: .peito
        case .costas, .trapezio: .costas
        case .lombar, .abdomen: .core
        case .ombros: .ombros
        case .biceps, .triceps, .antebraco: .bracos
        case .quadriceps, .posteriores, .gluteos, .panturrilha: .pernas
        case .cardio: nil
        }
    }

    public struct Summary: Equatable, Sendable {
        public var workouts = 0
        public var durationMin = 0
        public var volume = 0.0
        public var sets = 0
        public init() {}
    }

    static func finished(_ list: [Workout], from: String, to: String) -> [Workout] {
        list.filter { $0.endedAt != nil && $0.day >= from && $0.day <= to }
    }

    /// Totais de um período (dias inclusive).
    public static func summary(_ list: [Workout], from: String, to: String) -> Summary {
        var s = Summary()
        for w in finished(list, from: from, to: to) {
            s.workouts += 1
            s.durationMin += w.durationMin()
            s.volume += w.volume
            s.sets += w.completedSets
        }
        return s
    }

    /// Séries por grupo (secundários contam meia série).
    public static func setsPerGroup(_ list: [Workout], exercises: [String: Exercise], from: String, to: String) -> [Group: Double] {
        var out: [Group: Double] = [:]
        for (m, n) in TrainingMath.setsPerMuscle(list, exercises: exercises, from: from, to: to) {
            if let g = group(m) { out[g, default: 0] += n }
        }
        return out
    }

    public struct WeekMuscles: Identifiable, Sendable {
        public var weekStart: String
        public var sets: [Muscle: Double]
        public var id: String { weekStart }
    }

    /// Séries por músculo em cada semana (segunda a domingo), da mais antiga para a atual.
    public static func weeklyMuscleSets(_ list: [Workout], exercises: [String: Exercise], weeks: Int, today: String) -> [WeekMuscles] {
        let current = TrainingMath.weekStart(today)
        return (0..<max(1, weeks)).reversed().map { i in
            let start = DayKey.adding(-7 * i, to: current)
            return WeekMuscles(weekStart: start,
                               sets: TrainingMath.setsPerMuscle(list, exercises: exercises, from: start, to: DayKey.adding(6, to: start)))
        }
    }

    /// Exercícios mais feitos no período (quantos treinos tiveram o exercício), do mais feito ao menos.
    public static func exerciseCounts(_ list: [Workout], from: String, to: String) -> [(exerciseId: String, count: Int)] {
        var counts: [String: Int] = [:]
        for w in finished(list, from: from, to: to) {
            for id in Set(w.exercises.map(\.exerciseId)) { counts[id, default: 0] += 1 }
        }
        return counts.map { ($0.key, $0.value) }.sorted { $0.count == $1.count ? $0.exerciseId < $1.exerciseId : $0.count > $1.count }
    }

    public struct Month: Identifiable, Sendable {
        /// "2026-11"
        public var month: String
        public var summary: Summary
        public var id: String { month }
    }

    /// Primeiro e último dia de um mês "yyyy-MM".
    public static func monthRange(_ month: String) -> (from: String, to: String) {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return (month + "-01", month + "-31") }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let first = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: 1))!
        let days = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        return (String(format: "%@-01", month), String(format: "%@-%02d", month, days))
    }

    public static func addMonths(_ n: Int, to month: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return month }
        let total = parts[0] * 12 + (parts[1] - 1) + n
        return String(format: "%04d-%02d", total / 12, total % 12 + 1)
    }

    /// Os últimos `months` meses até `month` (mais antigo primeiro).
    public static func monthly(_ list: [Workout], months: Int, endingAt month: String) -> [Month] {
        (0..<max(1, months)).reversed().map { i in
            let m = addMonths(-i, to: month)
            let r = monthRange(m)
            return Month(month: m, summary: summary(list, from: r.from, to: r.to))
        }
    }
}
