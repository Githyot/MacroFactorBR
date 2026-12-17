import Foundation

/// Base embutida: TACO completa (NEPA/Unicamp, 4ª ed.) + suplementos e itens que a TACO não tem.
/// O arquivo `taco.json` é gerado a partir de src/data/taco.ts por scripts/export-taco-swift.ts.
public enum FoodDatabase {
    public static let builtIn: [Food] = {
        guard let url = Bundle.module.url(forResource: "taco", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        return (try? decoder.decode([Food].self, from: data)) ?? []
    }()
}
