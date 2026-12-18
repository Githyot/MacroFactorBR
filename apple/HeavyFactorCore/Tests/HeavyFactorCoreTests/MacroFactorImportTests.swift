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
