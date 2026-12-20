import Testing
@testable import HeavyFactorCore

@Suite struct BeverageWaterTests {
    @Test func tacoDrinks() {
        #expect(BeverageWater.kind(name: "Refrigerante, tipo cola")?.waterPer100g == 89)
        #expect(BeverageWater.kind(name: "Café, infusão 10%")?.label == "Café")
        #expect(BeverageWater.kind(name: "Chá, mate, infusão 5%")?.label == "Chá")
        #expect(BeverageWater.kind(name: "Leite, de vaca, integral")?.waterPer100g == 88)
        #expect(BeverageWater.kind(name: "Leite, de vaca, desnatado, UHT")?.waterPer100g == 90)
        #expect(BeverageWater.kind(name: "Coco, água de")?.label == "Água de coco")
        #expect(BeverageWater.kind(name: "Cana, caldo de")?.label == "Suco")
        #expect(BeverageWater.kind(name: "Bebida isotônica, sabores variados")?.label == "Isotônico")
        #expect(BeverageWater.kind(name: "Refrigerante, tipo água tônica")?.label == "Água tônica")
    }

    @Test func brandsAndZero() {
        #expect(BeverageWater.kind(name: "Coca-Cola Zero")?.waterPer100g == 99)
        #expect(BeverageWater.kind(name: "Guaraná Antarctica")?.label == "Refrigerante")
        #expect(BeverageWater.kind(name: "Suco de laranja integral")?.label == "Suco")
        #expect(BeverageWater.kind(name: "Água mineral sem gás")?.waterPer100g == 100)
    }

    @Test func notDrinks() {
        for name in ["Café, pó, torrado", "Leite, de vaca, integral, pó", "Leite, condensado", "Cerveja, pilsen",
                     "Cana, aguardente", "Atum, conserva em água", "Chocolate, ao leite", "Doce de leite",
                     "Leite, de coco", "Bolo de laranja", "Biscoito, salgado, cream cracker", "Tomate, cru",
                     "Arroz, tipo 1, cozido", "Pão, de forma, integral"] {
            #expect(BeverageWater.kind(name: name) == nil, "\(name)")
        }
    }

    @Test func mlFromGrams() {
        #expect(BeverageWater.ml(name: "Refrigerante, tipo cola", grams: 350) == 311.5)
        #expect(BeverageWater.ml(name: "Arroz, tipo 1, cozido", grams: 150) == 0)
        let e = [DiaryEntry(date: "2026-12-20", meal: .lunch, foodId: "a", grams: 200),
                 DiaryEntry(date: "2026-12-20", meal: .lunch, foodId: "b", grams: 150)]
        let names = ["a": "Café, infusão 10%", "b": "Arroz, tipo 1, cozido"]
        let d = BeverageWater.drinks(e, name: { names[$0] })
        #expect(d.count == 1 && d[0].ml == 198)
    }
}
