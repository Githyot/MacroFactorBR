import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct MacroFactorImportTests {
    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name)"))
    }

    @Test func readsCompressedWorkbook() throws {
        let tables = try XLSXReader.read(fixture("macrofactor-sample.xlsx"))
        #expect(tables.map(\.name) == ["Calories & Macros", "Micronutrients", "Scale Weight", "Body Metrics", "Weight Trend", "Expenditure", "Steps"])
        #expect(tables[0].rows[0][1] == .text("Calories (kcal)"))
        #expect(tables[0].rows.count == 31)
    }

    @Test func importsEveryKindOfData() throws {
        let r = try MacroFactorImport.parse(fixture("macrofactor-sample.xlsx"))
        #expect(r.daily.count == 30)
        let first = r.daily["2026-10-29"]!
        #expect(first[.kcal] == 1800 && first[.protein] == 150 && first[.fat] == 60 && first[.carbs] == 180)
        #expect(first[.sodium] == 2300.5 && first[.vitaminB12] == 4.5 && first[.fiber] == 20)
        #expect(r.weights.count == 15)
        #expect(r.weights.first?.date == "2026-10-30" && r.weights.first?.kg == 71.6)
        // Balança no dia 30 (24%) vence a avaliação visual (27%) do mesmo dia.
        #expect(r.bodyFat.first { $0.date == "2026-10-30" }?.pct == 24)
        #expect(r.measurements.count == 1)
        #expect(r.measurements[0].cm[.waist] == 82 && r.measurements[0].cm[.chest] == 98.5 && r.measurements[0].cm[.leftBicep] == 34)
        #expect(r.expenditure["2026-10-30"] == 2346)
        #expect(r.steps.count == 30)
    }

    @Test func roundTripsOwnExport() throws {
        let input = DataExport.Input(
            dailyNutrients: ["2026-12-01": [.kcal: 2000, .protein: 150, .fat: 60, .carbs: 210, .sodium: 2300]],
            weights: [WeightEntry(date: "2026-12-01", kg: 70.5)],
            bodyFat: [BodyFatReading(date: "2026-12-01", pct: 23.4)],
            measurements: [BodyMeasurement(date: "2026-12-01", cm: [.waist: 82, .leftThigh: 55])],
            expenditure: [ExpenditurePoint(date: "2026-12-01", kcal: 2300, updated: true)],
            steps: ["2026-12-01": 8000], checkIns: []
        )
        let r = try MacroFactorImport.parse(XLSXWriter.data(DataExport.sheets(input)))
        #expect(r.daily["2026-12-01"]?[.kcal] == 2000 && r.daily["2026-12-01"]?[.sodium] == 2300)
        #expect(r.weights == [WeightEntry(date: "2026-12-01", kg: 70.5, source: .app)])
        #expect(r.bodyFat.first?.pct == 23.4)
        #expect(r.measurements.first?.cm[.leftThigh] == 55)
        #expect(r.expenditure["2026-12-01"] == 2300)
    }

    @Test func seededExpenditureContinuesFromImportedValue() {
        let seed = ["2026-10-30": 2346, "2026-10-31": 2340]
        let e = Expenditure.estimate(weights: [], intakeByDate: [:], today: "2026-11-02", startTdee: 2600, seed: seed)
        #expect(e.series.first?.kcal == 2346)
        #expect(e.tdee == 2340)
        #expect(e.isAdaptive)
    }

    @Test func importsFoodLogCSV() throws {
        let text = String(decoding: try fixture("macrofactor-foodlog-sample.csv"), as: UTF8.self)
        #expect(MacroFactorImport.isFoodLogCSV(text))
        let log = MacroFactorImport.foodLog(from: text)
        #expect(log.entries.count == 4)
        #expect(log.foods.count == 3) // os dois ovos são o mesmo alimento
        let egg = log.foods.first { $0.name == "Egg Scrambled" }!
        #expect(egg.servingGrams == 61 && egg.servingDescription == "large egg")
        #expect(abs((egg.per100g[.kcal] ?? 0) - 149.18) < 0.1)
        let rice = log.foods.first { $0.name.hasPrefix("Arroz") }!
        #expect(rice.name == "Arroz, \"branco\", cozido" && rice.servingGrams == nil)
        let e = log.entries
        #expect(e.map(\.meal) == [.breakfast, .breakfast, .lunch, .supper])
        #expect(e[2].grams == 150 && e[2].note == nil)
        #expect(e[3].grams == 45)
        // Totais do dia batem com a soma das linhas.
        let foods = Dictionary(uniqueKeysWithValues: log.foods.map { ($0.id, $0) })
        let t = Diary.totals(e, foods: foods)
        #expect(abs((t[.kcal] ?? 0) - 554) < 1 && abs((t[.protein] ?? 0) - 52) < 0.5)
        // Reimportar gera os mesmos ids.
        #expect(MacroFactorImport.foodLog(from: text).entries.map(\.id) == e.map(\.id))
        #expect(Set(log.foods.map(\.id)) == Set(MacroFactorImport.foodLog(from: text).foods.map(\.id)))
    }

    @Test func realFoodLogIfAvailable() throws {
        guard let path = ProcessInfo.processInfo.environment["MF_CSV"] else { return }
        let text = try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)
        let log = MacroFactorImport.foodLog(from: text)
        let foods = Dictionary(uniqueKeysWithValues: log.foods.map { ($0.id, $0) })
        let byDay = Dictionary(grouping: log.entries, by: \.date)
        let d = byDay["2026-12-04"] ?? []
        print("MF CSV: \(log.entries.count) entradas, \(log.foods.count) alimentos, \(byDay.count) dias; 04/12 = \(Diary.totals(d, foods: foods)[.kcal] ?? 0) kcal, P \(Diary.totals(d, foods: foods)[.protein] ?? 0)")
        #expect(!log.entries.isEmpty)
        print("MF CSV nomes únicos: \(Set(log.foods.map(\.name)).count)")
    }

    @Test func rejectsNonSpreadsheet() {
        #expect(throws: (any Error).self) { try XLSXReader.read(Data("oi".utf8)) }
    }

    /// Confere com uma exportação real, se o caminho for passado (não vai para o repositório).
    @Test func realExportIfAvailable() throws {
        guard let path = ProcessInfo.processInfo.environment["MF_XLSX"] else { return }
        let r = try MacroFactorImport.parse(Data(contentsOf: URL(fileURLWithPath: path)))
        print("MF: dias \(r.daily.count), pesagens \(r.weights.count), gordura \(r.bodyFat.count), medidas \(r.measurements.count), gasto \(r.expenditure.count), passos \(r.steps.count)")
        print("MF: último gasto \(r.expenditure.max { $0.key < $1.key }!), gordura \(r.bodyFat.map { "\($0.date)=\($0.pct)" })")
        #expect(!r.daily.isEmpty && !r.weights.isEmpty && !r.expenditure.isEmpty)
    }
}
