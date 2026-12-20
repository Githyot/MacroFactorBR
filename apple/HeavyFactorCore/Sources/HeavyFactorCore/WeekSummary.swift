import Foundation

/// Média dos últimos 7 dias (só dias com diário) e em quantos a pessoa ficou na meta.
public struct WeekSummary: Equatable, Sendable {
    public var loggedDays: Int
    public var avgKcal: Double
    public var avgProtein: Double
    public var avgFiber: Double
    /// Dias com kcal a até 10% da meta.
    public var kcalOnTarget: Int
    /// Dias com pelo menos 90% da proteína.
    public var proteinOnTarget: Int

    /// - Parameter days: os 7 dias (AAAA-MM-DD); dias sem diário (< 800 kcal) ficam fora da média.
    public static func compute(days: [String], totals: (String) -> Nutrients, kcalGoal: (String) -> Double,
                               proteinGoal: Double) -> WeekSummary {
        let logged = days.map { ($0, totals($0)) }.filter { ($0.1[.kcal] ?? 0) >= 800 }
        let n = Double(max(1, logged.count))
        func avg(_ k: NutrientKey) -> Double { logged.reduce(0) { $0 + ($1.1[k] ?? 0) } / n }
        return WeekSummary(
            loggedDays: logged.count,
            avgKcal: avg(.kcal), avgProtein: avg(.protein), avgFiber: avg(.fiber),
            kcalOnTarget: logged.filter { d, t in
                let g = kcalGoal(d)
                return g > 0 && abs((t[.kcal] ?? 0) - g) <= g * 0.1
            }.count,
            proteinOnTarget: logged.filter { _, t in proteinGoal > 0 && (t[.protein] ?? 0) >= proteinGoal * 0.9 }.count
        )
    }
}
