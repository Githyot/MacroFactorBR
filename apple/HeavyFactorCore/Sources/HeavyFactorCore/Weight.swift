import Foundation

/// Uma pesagem por dia. `source` diz de onde veio (app ou Apple Saúde).
public struct WeightEntry: Codable, Hashable, Identifiable, Sendable {
    public enum Source: String, Codable, Sendable { case app, health }
    public var date: String
    public var kg: Double
    public var source: Source?
    public var id: String { date }

    public init(date: String, kg: Double, source: Source? = .app) {
        self.date = date
        self.kg = kg
        self.source = source
    }
}

public enum WeightMath {
    /// Peso de tendência por média móvel exponencial no tempo (suaviza água, sal, intestino).
    ///
    /// `alpha` vale por dia, não por pesagem: um intervalo de 5 dias sem pesar puxa a tendência como 5 dias.
    /// Depois de `resetAfterDays` sem pesagem, a tendência recomeça do peso novo; e as primeiras pesagens de
    /// cada trecho entram com mais peso (média simples até `alpha` alcançar 1/n), para a curva não ficar
    /// presa num valor antigo. Assim ela passa pelo meio da nuvem de pontos.
    public static func trend(_ entries: [WeightEntry], alpha: Double = 0.1, resetAfterDays: Int = 21) -> [WeightEntry] {
        var out: [WeightEntry] = []
        var t: Double?
        var lastDay: Int?
        var n = 0
        for e in entries.sorted(by: { $0.date < $1.date }) {
            let day = dayIndex(e.date)
            let gap = lastDay.map { day - $0 } ?? Int.max
            if t == nil || gap > resetAfterDays {
                t = e.kg
                n = 1
            } else {
                n += 1
                let perDay = 1 - pow(1 - alpha, Double(max(1, gap)))
                // Início do trecho: média simples (1/n) até a média móvel assumir.
                let a = max(perDay, 1 / Double(n))
                t = t! + a * (e.kg - t!)
            }
            lastDay = day
            out.append(WeightEntry(date: e.date, kg: t!, source: e.source))
        }
        return out
    }

    /// Junta as pesagens do app com as do Apple Saúde: uma por dia, o Saúde vence quando os dois têm o mesmo dia
    /// (ele também guarda as pesagens que o app gravou, inclusive de balanças inteligentes).
    public static func merge(local: [WeightEntry], health: [WeightEntry]) -> [WeightEntry] {
        var byDate: [String: WeightEntry] = [:]
        for e in local { byDate[e.date] = e }
        for e in health { byDate[e.date] = e }
        return byDate.values.sorted { $0.date < $1.date }
    }

    // MARK: Gasto adaptativo

    public static let minLoggedDays = 10
    public static let minWeighIns = 5
    public static let windowDays = 28

    public enum Adaptive: Equatable, Sendable {
        case ok(tdee: Int, weeklyChangeKg: Double, avgIntake: Int, loggedDays: Int)
        case insufficient(loggedDays: Int, weighIns: Int)

        public var tdee: Double? {
            if case let .ok(t, _, _, _) = self { return Double(t) }
            return nil
        }
    }

    private static func dayIndex(_ key: String) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let d = DayKey.date(key, calendar: utc)
        return Int((d.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// Estima o gasto real a partir do que a pessoa comeu e de como o peso de tendência mudou (janela de 28 dias).
    public static func adaptiveTdee(weights: [WeightEntry], intakeByDate: [String: Double], today: String) -> Adaptive {
        let end = dayIndex(today)
        let start = end - windowDays + 1
        func inWindow(_ d: String) -> Bool { (start...end).contains(dayIndex(d)) }

        // Dias com menos de 800 kcal provavelmente estão incompletos.
        let intakes = intakeByDate.filter { inWindow($0.key) && $0.value >= 800 }
        let windowWeights = weights.filter { inWindow($0.date) }
        guard intakes.count >= minLoggedDays, windowWeights.count >= minWeighIns else {
            return .insufficient(loggedDays: intakes.count, weighIns: windowWeights.count)
        }
        let points = trend(weights).filter { inWindow($0.date) }.map { (x: Double(dayIndex($0.date)), y: $0.kg) }
        let n = Double(points.count)
        let mx = points.reduce(0) { $0 + $1.x } / n
        let my = points.reduce(0) { $0 + $1.y } / n
        var num = 0.0, den = 0.0
        for p in points {
            num += (p.x - mx) * (p.y - my)
            den += (p.x - mx) * (p.x - mx)
        }
        let kgPerDay = den == 0 ? 0 : num / den
        let avg = intakes.values.reduce(0, +) / Double(intakes.count)
        let tdee = avg - kgPerDay * TargetsMath.kcalPerKg
        return .ok(tdee: Int(tdee.rounded()), weeklyChangeKg: kgPerDay * 7, avgIntake: Int(avg.rounded()), loggedDays: intakes.count)
    }
}
