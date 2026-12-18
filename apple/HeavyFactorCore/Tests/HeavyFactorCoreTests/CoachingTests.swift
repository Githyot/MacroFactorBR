import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct CoachingTests {
    let hp = Profile(sex: .male, birthDate: DayKey.date("1996-01-01"), heightCm: 175, weightKg: 70.8, bodyFatPct: 24,
                     activity: .moderate, goal: .cut, proteinPerKg: 2.2, mealsPerDay: 4,
                     goalWeightKg: 63, weeklyRatePct: 0.5)

    @Test func civilDays() {
        #expect(CivilDay.number("1970-01-01") == 0)
        #expect(CivilDay.key(CivilDay.number("2026-12-17")) == "2026-12-17")
        #expect(CivilDay.key(CivilDay.number("2024-02-29") + 1) == "2024-03-01")
        #expect(CivilDay.weekday("2026-12-17") == 5) // quinta
        #expect(CivilDay.weekday("2026-12-20") == 1) // domingo
    }

    /// Mesmos dados do programa que o MacroFactor deu: gasto 2108, 70,79 kg, perder 0,5%/semana → 1710 kcal, 157 P, 57 G, 142 C.
    @Test func matchesMacroFactorProgram() {
        let exp = ExpenditureEstimate(tdee: 2108, formulaTdee: 2346, series: [], loggedDays: 15, weighIns: 8,
                                      avgIntake: 1800, weeklyChangeKg: 0.02, updatedDays: 30)
        let c = Coach.checkIn(profile: hp, expenditure: exp, trendWeightKg: 70.79, bodyFat: (24, .measured),
                              previous: nil, today: "2026-12-17")
        #expect(abs(c.kcal - 1710) <= 15)
        #expect(abs(c.protein - 157) <= 2)
        #expect(abs(c.fat - 57) <= 2)
        #expect(abs(c.carbs - 142) <= 5)
        #expect(c.weeklyRatePct == -0.5)
        #expect(c.leanMassKg! > 53 && c.leanMassKg! < 54)
    }

    @Test func expenditureMovesTowardObservedAndFreezes() {
        // Peso estável comendo 2000 kcal: o gasto real é ~2000, a fórmula dizia 2400.
        var weights: [WeightEntry] = []
        var intake: [String: Double] = [:]
        let start = CivilDay.number("2026-01-01")
        for i in 0..<60 {
            let d = CivilDay.key(start + i)
            intake[d] = 2000
            if i % 2 == 0 { weights.append(WeightEntry(date: d, kg: 80 + (i % 4 == 0 ? 0.3 : -0.3))) }
        }
        let e = Expenditure.estimate(weights: weights, intakeByDate: intake, today: CivilDay.key(start + 59), startTdee: 2400)
        #expect(e.isCalibrated)
        #expect(e.tdee < 2150 && e.tdee > 1950)
        // Sem nada nos primeiros 6 dias, fica na fórmula.
        #expect(e.series.first!.kcal == 2400)
        // Muda pouco por dia.
        for (a, b) in zip(e.series, e.series.dropFirst()) { #expect(abs(a.kcal - b.kcal) <= 16) }

        // Duas semanas sem diário: o valor congela.
        let later = Expenditure.estimate(weights: weights, intakeByDate: intake, today: CivilDay.key(start + 73), startTdee: 2400)
        #expect(later.series.suffix(8).allSatisfy { !$0.updated })
        #expect(later.tdee == later.series[later.series.count - 8].kcal)
    }

    @Test func weightLossRaisesNoFlagButLowersTdee() {
        // Comendo 2500 e perdendo 0,5 kg/semana: gasto ≈ 2500 + 0,5×7700/7 = 3050.
        var weights: [WeightEntry] = []
        var intake: [String: Double] = [:]
        let start = CivilDay.number("2026-03-01")
        for i in 0..<120 {
            let d = CivilDay.key(start + i)
            intake[d] = 2500
            weights.append(WeightEntry(date: d, kg: 90 - 0.5 / 7 * Double(i)))
        }
        let e = Expenditure.estimate(weights: weights, intakeByDate: intake, today: CivilDay.key(start + 119), startTdee: 2600)
        #expect(abs(e.tdee - 3050) < 80)
        #expect(abs(e.weeklyChangeKg + 0.5) < 0.05)
    }

    @Test func bodyFatEstimate() {
        let readings = [BodyFatReading(date: "2026-12-01", pct: 24), BodyFatReading(date: "2026-12-10", pct: 32.5),
                        BodyFatReading(date: "2026-12-12", pct: 23), BodyFatReading(date: "2026-12-14", pct: 23.6)]
        // Mediana das últimas 2 semanas ignora a leitura absurda de 32,5%.
        let m = Coach.estimateBodyFat(readings: readings, trendWeightKg: 70, weightOn: { _ in 70 }, previous: nil,
                                      profile: hp, today: "2026-12-17")
        #expect(m.source == .measured)
        #expect(m.pct! > 23 && m.pct! < 24.5)

        // Sem medição recente: projeta a última pela perda de peso (perde mais gordura que massa magra).
        let p = Coach.estimateBodyFat(readings: [BodyFatReading(date: "2026-10-01", pct: 24)], trendWeightKg: 68,
                                      weightOn: { _ in 71 }, previous: nil, profile: hp, today: "2026-12-17")
        #expect(p.source == .projected)
        #expect(p.pct! < 24 && p.pct! > 21)
        #expect(BodyComposition.project(bodyFatPct: 15, fromWeightKg: 80, toWeightKg: 84) > 15)
    }

    @Test func goalWeightReachedSwitchesToMaintenance() {
        var p = hp
        p.goalWeightKg = 71
        let r = Coach.rate(p, weightKg: 70.5)
        #expect(r.goalReached && r.pct == 0)
        // Perto do alvo não passa dele.
        p.goalWeightKg = 70.6
        let near = Coach.rate(p, weightKg: 70.8)
        #expect(!near.goalReached && near.pct > -0.5 && near.pct < 0)
    }

    @Test func weeklyChangeIsCapped() {
        let exp = ExpenditureEstimate(tdee: 3000, formulaTdee: 2400, series: [], loggedDays: 20, weighIns: 10,
                                      avgIntake: 2500, weeklyChangeKg: -0.5, updatedDays: 40)
        var prev = Coach.checkIn(profile: hp, expenditure: exp, trendWeightKg: 70, bodyFat: (nil, .unknown), previous: nil, today: "2026-12-01")
        prev.kcal = 2000
        let c = Coach.checkIn(profile: hp, expenditure: exp, trendWeightKg: 70, bodyFat: (nil, .unknown), previous: prev, today: "2026-12-08")
        #expect(abs(c.kcal - 2300) <= 5)
        #expect(c.previousKcal == 2000)
    }

    @Test func targetsFollowProfileChangesBetweenCheckIns() {
        let exp = ExpenditureEstimate(tdee: 2500, formulaTdee: 2400, series: [], loggedDays: 20, weighIns: 10,
                                      avgIntake: 2200, weeklyChangeKg: -0.3, updatedDays: 40)
        let c = Coach.checkIn(profile: hp, expenditure: exp, trendWeightKg: 70, bodyFat: (20, .measured), previous: nil, today: "2026-12-01")
        let same = Coach.targets(profile: hp, last: c)
        #expect(same.kcal == c.kcal && same.protein == c.protein && same.tdeeSource == .checkIn)
        var bulk = hp
        bulk.goal = .bulk
        bulk.weeklyRatePct = 0.25
        bulk.goalWeightKg = nil
        let t = Coach.targets(profile: bulk, last: c)
        #expect(t.kcal > 2500)
        var lowCarb = hp
        lowCarb.macroProgram = .lowCarb
        let lc = Coach.targets(profile: lowCarb, last: c)
        #expect(Double(lc.carbs * 4) <= Double(lc.kcal) * 0.31)
        #expect(lc.fat > same.fat)
    }

    @Test func proteinUsesLeanMassOnlyWhenBodyFatIsHigh() {
        #expect(Coach.proteinBasisKg(weightKg: 70, bodyFatPct: 24, sex: .male) == 70)
        #expect(Coach.proteinBasisKg(weightKg: 120, bodyFatPct: 40, sex: .male) < 100)
    }

    @Test func checkInSchedule() {
        let last = Coach.checkIn(profile: hp, expenditure: ExpenditureEstimate(tdee: 2300, formulaTdee: 2300, series: [], loggedDays: 0,
                                                                               weighIns: 0, avgIntake: nil, weeklyChangeKg: 0, updatedDays: 0),
                                 trendWeightKg: 70, bodyFat: (nil, .unknown), previous: nil, today: "2026-12-14") // segunda
        #expect(!Coach.isDue(last: last, firstDataDate: nil, weekday: 2, today: "2026-12-17"))
        #expect(Coach.isDue(last: last, firstDataDate: nil, weekday: 2, today: "2026-12-21"))
        #expect(Coach.daysUntilCheckIn(last: last, weekday: 2, today: "2026-12-17") == 4)
        #expect(!Coach.isDue(last: nil, firstDataDate: "2026-12-15", weekday: 2, today: "2026-12-17"))
        #expect(Coach.isDue(last: nil, firstDataDate: "2026-12-01", weekday: 2, today: "2026-12-17"))
    }

    @Test func xlsxIsAValidZip() throws {
        #expect(ZipWriter.crc32(Data("123456789".utf8)) == 0xCBF4_3926)
        #expect(XLSXWriter.column(0) == "A" && XLSXWriter.column(25) == "Z" && XLSXWriter.column(26) == "AA")
        let input = DataExport.Input(
            dailyNutrients: ["2026-12-01": [.kcal: 2000, .protein: 150, .fat: 60, .carbs: 210, .sodium: 2300]],
            weights: [WeightEntry(date: "2026-12-01", kg: 70.5), WeightEntry(date: "2026-12-03", kg: 70.1)],
            bodyFat: [BodyFatReading(date: "2026-12-01", pct: 23.4)],
            measurements: [BodyMeasurement(date: "2026-12-01", cm: [.waist: 82])],
            expenditure: [ExpenditurePoint(date: "2026-12-01", kcal: 2300, updated: true)],
            steps: ["2026-12-01": 8000],
            checkIns: []
        )
        let sheets = DataExport.sheets(input)
        #expect(sheets.count == 8)
        #expect(sheets[4].rows.count == 3) // tendência diária de 01 a 03
        let data = XLSXWriter.data(sheets)
        #expect(data.prefix(2) == Data("PK".utf8))
        if let out = ProcessInfo.processInfo.environment["XLSX_OUT"] {
            try data.write(to: URL(fileURLWithPath: out))
        }
    }
}
