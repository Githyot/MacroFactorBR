import Foundation
import Testing
@testable import HeavyFactorCore

private func date(_ key: String) -> Date { DayKey.date(key) }

@Suite struct TargetsTests {
    let profile = Profile(sex: .male, birthDate: date("1996-01-01"), heightCm: 180, weightKg: 80,
                          activity: .moderate, goal: .bulk, proteinPerKg: 2, mealsPerDay: 4)

    @Test func mifflinAndMacros() {
        let today = date("2026-06-01")
        // 10*80 + 6,25*180 - 5*30 + 5 = 1780
        #expect(TargetsMath.bmr(profile, today: today) == 1780)
        let t = Targets.compute(profile, today: today)
        #expect(t.tdee == 2759)
        #expect(t.protein == 160)
        #expect(t.proteinPerMeal == 40)
        // superávit fica entre 5 e 15% do gasto
        #expect(t.kcal > 2759 && t.kcal <= Int(2759 * 1.15) + 1)
        #expect(abs(t.protein * 4 + t.fat * 9 + t.carbs * 4 - t.kcal) <= 10)
    }

    @Test func cutDeficitAndAdaptive() {
        var p = profile
        p.goal = .cut
        let t = Targets.compute(p, adaptiveTdee: 3000)
        #expect(t.tdeeSource == .adaptive)
        #expect(t.kcal < 3000 && t.kcal >= 2250)
    }

    @Test func carbCyclingKeepsWeeklyAverage() {
        var p = profile
        p.carbCycling = true
        p.trainingDays = 4
        let t = Targets.compute(p, today: date("2026-06-01"))
        let train = t.forDay(p, isTrainingDay: true).kcal
        let rest = t.forDay(p, isTrainingDay: false).kcal
        #expect(abs((train * 4 + rest * 3) / 7 - t.kcal) <= 2)
    }
}

@Suite struct FoodTests {
    @Test func gtin() {
        #expect(isValidGtin("7891000100103"))
        #expect(!isValidGtin("7891000100104"))
        #expect(!isValidGtin("abc"))
    }

    @Test func builtInDatabaseLoads() {
        #expect(FoodDatabase.builtIn.count > 590)
        #expect(FoodDatabase.builtIn.contains { $0.id == "generico-whey-concentrado" })
    }

    @Test func searchUnderstandsRegionalNamesAndPlural() {
        let db = FoodDatabase.builtIn
        #expect(FoodSearch.search(db, query: "ovos").first?.name.hasPrefix("Ovo, de galinha, inteiro, cozido") == true)
        #expect(FoodSearch.search(db, query: "aipim").contains { $0.name.lowercased().contains("mandioca") })
        #expect(FoodSearch.search(db, query: "feijão").first?.name.contains("cru") == false)
    }

    @Test func diaryTotals() {
        let food = Food(id: "x", name: "Teste", source: .manual, per100g: [.kcal: 200, .protein: 20])
        let e = DiaryEntry(date: "2026-01-01", meal: .lunch, foodId: "x", grams: 150)
        let t = Diary.totals([e], foods: ["x": food])
        #expect(t[.kcal] == 300)
        #expect(t[.protein] == 30)
    }
}

@Suite struct LabelTests {
    @Test func newFormatPer100() {
        let text = """
        INFORMAÇÃO NUTRICIONAL
        Porções por embalagem: 30 | Porção: 30 g (1 scoop)
        100 g 30 g %VD*
        Valor energético (kcal) 400 120 6
        Carboidratos (g) 9,0 2,7 1
        Açúcares totais (g) 3,0 0,9
        Proteínas (g) 78 23 46
        Gorduras totais (g) 6,o 1,8 3
        Gorduras saturadas (g) 3,0 0,9 5
        Sódio (mg) 200 60 3
        """
        let r = LabelParser.parse(text)
        #expect(r.format == .per100)
        #expect(r.per100g[.kcal] == 400)
        #expect(r.per100g[.protein] == 78)
        #expect(r.per100g[.fat] == 6)
        #expect(r.per100g[.saturatedFat] == 3)
        #expect(r.per100g[.sodium] == 200)
        #expect(r.serving?.amount == 30)
        #expect(r.warnings.isEmpty)
    }

    @Test func oldFormatPerServing() {
        let text = """
        Porção de 50 g (1 unidade)
        Valor energético 150 kcal = 630 kJ 8%
        Carboidratos 20 g 7%
        Proteínas 5,0 g 7%
        Gorduras totais 5,0 g 9%
        """
        let r = LabelParser.parse(text)
        #expect(r.format == .perServing)
        #expect(r.per100g[.kcal] == 300)
        #expect(r.per100g[.carbs] == 40)
        #expect(r.per100g[.protein] == 10)
    }

    @Test func rebuildsRowsFromOcrBoxes() {
        let words = [
            LabelParser.OcrWord(text: "Proteínas", left: 0, top: 10, width: 50, height: 10),
            LabelParser.OcrWord(text: "Carboidratos", left: 0, top: 30, width: 50, height: 10),
            LabelParser.OcrWord(text: "12", left: 100, top: 11, width: 10, height: 10),
            LabelParser.OcrWord(text: "40", left: 100, top: 31, width: 10, height: 10),
        ]
        #expect(LabelParser.lines(from: words) == "Proteínas 12\nCarboidratos 40")
    }

    /// Tabela do panetone Dia fotografada torta: nome à esquerda e números em colunas.
    static func tiltedPanettone(slope: Double, withSlope: Bool) -> [LabelParser.OcrWord] {
        let rows: [[String]] = [
            ["INFORMAÇÃO NUTRICIONAL"], ["Porções por embalagem: 6"], ["Porção: 80 g (1 fatia)"],
            ["", "100 g", "80 g", "%VD*"],
            ["Valor energético (kcal)", "335", "268", "13"], ["Carboidratos totais (g)", "51", "41", "14"],
            ["Açúcares totais (g)", "24", "19"], ["Proteínas (g)", "7,0", "5,6", "11"],
            ["Gorduras totais (g)", "11", "8,8", "14"], ["Fibras alimentares (g)", "2,3", "1,8", "7"],
            ["Sódio (mg)", "243", "194", "10"],
        ]
        let cols: [Double] = [40, 560, 720, 880]
        var words: [LabelParser.OcrWord] = []
        for (r, row) in rows.enumerated() {
            for (c, text) in row.enumerated() where !text.isEmpty {
                let left = cols[c], width = Double(text.count) * 11, y = 100 + Double(r) * 32
                let top = slope >= 0 ? y + left * slope : y + (left + width) * slope
                words.append(.init(text: text, left: left, top: top, width: width, height: 20 + width * abs(slope),
                                   slope: withSlope ? slope : nil))
            }
        }
        return words
    }

    @Test(arguments: [0.04, 0.06, -0.06, 0.1])
    func straightensTiltedPhoto(slope: Double) {
        let r = LabelParser.parse(LabelParser.lines(from: Self.tiltedPanettone(slope: slope, withSlope: true)))
        #expect(r.format == .per100)
        #expect(r.serving?.amount == 80)
        #expect(r.per100g[.kcal] == 335)
        #expect(r.per100g[.carbs] == 51)
        #expect(r.per100g[.protein] == 7)
        #expect(r.per100g[.fat] == 11)
        #expect(r.per100g[.sodium] == 243)
        #expect(r.warnings.isEmpty)
    }

    @Test func tiltedPhotoWithoutSlopeScramblesRows() {
        let r = LabelParser.parse(LabelParser.lines(from: Self.tiltedPanettone(slope: 0.06, withSlope: false)))
        #expect(r.per100g[.carbs] != 51)
    }

    @Test func borrowsNumbersFromOrphanLine() {
        let r = LabelParser.parse("Porção: 80 g (1 fatia)\n100 g 80 g %VD*\nValor energético (kcal)\n335 268 13\nCarboidratos totais (g)\n51 41 14\nProteínas (g) 7,0 5,6 11\nGorduras totais (g)\n11 g 8,8 g 14%")
        #expect(r.per100g[.kcal] == 335)
        #expect(r.per100g[.carbs] == 51)
        #expect(r.per100g[.protein] == 7)
        #expect(r.per100g[.fat] == 11)
        #expect(r.warnings.isEmpty)
        let up = LabelParser.parse("100 g 80 g\nProteínas (g) 7 5,6\n11 8,8\nGorduras totais (g)\nValor energético (kcal) 335 268\nCarboidratos (g) 51 41")
        #expect(up.per100g[.fat] == 11)
        #expect(LabelParser.slope(from: (0, 10), to: (100, 16)).map { abs($0 - 0.06) < 1e-9 } == true)
    }

    @Test func openFoodFactsConversion() throws {
        let json = #"{"status":1,"product":{"product_name":"Iogurte","brands":"Marca, Outra","nutriments":{"energy-kcal_100g":70,"proteins_100g":"9,0","sodium_100g":0.05}}}"#
        let d = try #require(OpenFoodFacts.draft(fromResponse: Data(json.utf8), barcode: "123"))
        #expect(d.brand == "Marca")
        #expect(d.per100g[.protein] == 9)
        #expect(d.per100g[.sodium] == 50)
    }
}

@Suite struct WeightTests {
    @Test func mergePrefersHealth() {
        let merged = WeightMath.merge(
            local: [.init(date: "2026-01-01", kg: 80), .init(date: "2026-01-02", kg: 80.5)],
            health: [.init(date: "2026-01-02", kg: 80.2, source: .health), .init(date: "2026-01-03", kg: 80.1, source: .health)]
        )
        #expect(merged.map(\.kg) == [80, 80.2, 80.1])
    }

    @Test func adaptiveTdeeFromStableWeight() {
        var weights: [WeightEntry] = []
        var intake: [String: Double] = [:]
        for i in 0..<28 {
            let d = DayKey.adding(-i, to: "2026-03-28")
            if i % 2 == 0 { weights.append(.init(date: d, kg: 80)) }
            intake[d] = 2600
        }
        let r = WeightMath.adaptiveTdee(weights: weights, intakeByDate: intake, today: "2026-03-28")
        #expect(r.tdee == 2600)
    }
}
