import Foundation

/// Base embutida: TACO completa (NEPA/Unicamp, 4ª ed.) + suplementos e itens que a TACO não tem.
/// O arquivo `taco.json` é gerado a partir de src/data/taco.ts por scripts/export-taco-swift.ts.
public enum FoodDatabase {
    public static let builtIn: [Food] = {
        guard let url = Bundle.module.url(forResource: "taco", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        var foods = (try? decoder.decode([Food].self, from: data)) ?? []
        // A TACO não tem macros para os leites fluidos: valores médios de rótulo para não registrar 0 kcal.
        for i in foods.indices {
            if let fill = missingMacros[foods[i].id] {
                foods[i].per100g.merge(fill) { old, _ in old }
            }
        }
        return foods
    }()

    static let missingMacros: [String: Nutrients] = [
        "taco-458": [.kcal: 59, .protein: 3.0, .carbs: 4.5, .sugars: 4.5, .fat: 3.3], // leite integral
        "taco-457": [.kcal: 35, .protein: 3.2, .carbs: 4.9, .sugars: 4.9, .fat: 0.2], // leite desnatado UHT
    ]
}
