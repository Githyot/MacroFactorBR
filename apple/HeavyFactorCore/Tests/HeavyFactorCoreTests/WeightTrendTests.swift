import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct WeightTrendTests {
    func day(_ i: Int) -> String {
        DayKey.adding(i, to: "2026-01-01")
    }

    /// Pesagens antigas mais baixas, meses sem pesar e depois um mês oscilando em torno de 70,8:
    /// a tendência tem que ficar no meio da nuvem, não presa no peso antigo.
    @Test func staysInTheMiddleAfterGap() {
        var w: [WeightEntry] = (0..<5).map { WeightEntry(date: day($0 * 7), kg: 65) }
        let noise = [0.4, -0.3, 0.6, -0.5, 0.2, -0.1, 0.5, -0.4, 0.3, -0.2]
        for i in 0..<34 where i % 6 != 5 { // alguns dias sem pesar
            w.append(WeightEntry(date: day(200 + i), kg: 70.8 + noise[i % noise.count]))
        }
        let t = WeightMath.trend(w)
        let recent = t.suffix(20).map(\.kg)
        let mean = w.suffix(20).map(\.kg).reduce(0, +) / 20
        #expect(abs(recent.last! - 70.8) < 0.4)
        #expect(recent.allSatisfy { abs($0 - mean) < 0.6 })
    }

    @Test func gapCountsAsDays() {
        // Duas pesagens com 10 dias entre elas puxam mais do que duas pesagens seguidas.
        let base = (0..<15).map { WeightEntry(date: day($0), kg: 70) }
        let seguida = WeightMath.trend(base + [WeightEntry(date: day(15), kg: 72)]).last!.kg
        let depois = WeightMath.trend(base + [WeightEntry(date: day(25), kg: 72)]).last!.kg
        #expect(depois > seguida)
        #expect(seguida > 70 && seguida < 70.5)
    }
}
