import Foundation
import Testing
@testable import HeavyFactorCore

@Suite struct ExerciseGuidesTests {
    @Test func guidesExistInBothLanguages() throws {
        let pt = try #require(TrainingLibrary.guide("puxada-frente", .pt))
        let en = try #require(TrainingLibrary.guide("puxada-frente", .en))
        #expect(pt.steps.contains { $0.contains("bolso de trás") })
        #expect(en.steps.count == pt.steps.count)
        #expect(TrainingLibrary.trainingRules(.pt).count == TrainingLibrary.trainingRules(.en).count)
        // Todo guia tem as duas línguas, com as mesmas seções.
        for (id, langs) in TrainingLibrary.guidesFile!.guides {
            #expect(langs["pt"]?.setup.isEmpty == false, "\(id) pt")
            #expect(langs["en"]?.setup.isEmpty == false, "\(id) en")
        }
    }

    @Test func pickClosestAnimation() {
        let items = [ExerciseDB.Item(exerciseId: "a", name: "Band Leg Extension", gifUrl: ""),
                     ExerciseDB.Item(exerciseId: "b", name: "lever leg extension", gifUrl: ""),
                     ExerciseDB.Item(exerciseId: "c", name: "hyperextension", gifUrl: "")]
        #expect(ExerciseDB.best(items, query: "lever leg extension")?.exerciseId == "b")
        #expect(TrainingLibrary.animationQuery("cadeira-extensora") == "lever leg extension")
        #expect(ExerciseDB.searchURL("leg press")?.absoluteString == "https://oss.exercisedb.dev/api/v1/exercises/search?search=leg%20press")
    }
}
