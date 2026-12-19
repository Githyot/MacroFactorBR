import Foundation
import Testing
@testable import HeavyFactorCore

// HTML sintético no formato das páginas da TBCA (valores inventados; os dados reais não vão para o repositório).
@Suite struct TBCATests {
    let list = """
    <table class='table'><thead><tr><th>C&oacute;digo</th><th>Nome</th><th>Nome Cient&iacute;fico</th><th>Grupo</th><th>Marca</th></tr></thead><tbody>\
    <tr><td><a href='int_composicao_alimentos.php?abc%3D%3D=x1'>XXX0001A</a></td><td><a href='int_composicao_alimentos.php?abc%3D%3D=x1'>Fruta teste, polpa, <i>in natura</i>, Brasil</a></td><td><a href='#'><i>Fructus</i></a></td><td><a href='#'>Frutas e derivados</a></td><td><a href='#'></a></td></tr>\
    <tr><td><a href='int_composicao_alimentos.php?abc%3D%3D=x2'>XXX0002B</a></td><td><a href='int_composicao_alimentos.php?abc%3D%3D=x2'>Feij&atilde;o teste, cozido</a></td><td><a href='#'></a></td><td><a href='#'>Leguminosas</a></td><td><a href='#'>Marca X</a></td></tr>\
    </tbody></table>
    """

    let detail = """
    <h5>Código: XXX0001A</h5><table id='tabela1'><thead><tr><th>Componente</th><th>Unidades</th><th>Valor por 100g</th>\
    <th>Colher sopa cheia (40 g)</th><th>Copo americano duplo (200 mL)</th><th>Pedaço/ Unidade/ Fatia (M) (1.200,5 g)</th></tr></thead><tbody>\
    <tr><td>Energia</td><td>kJ</td><td>418</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Energia</td><td>kcal</td><td>100</td><td>40</td><td>200</td><td>1</td></tr>\
    <tr><td>Carboidrato total</td><td>g</td><td>12,5</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Carboidrato disponível</td><td>g</td><td>9,0</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Proteína</td><td>g</td><td>3,25</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Lipídios</td><td>g</td><td>4,0</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Fibra alimentar</td><td>g</td><td>3,5</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Sódio</td><td>mg</td><td>tr</td><td>tr</td><td>tr</td><td>tr</td></tr>\
    <tr><td>Vitamina A (RE)</td><td>mcg</td><td>9,0</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Vitamina A (RAE)</td><td>mcg</td><td>4,5</td><td>1</td><td>1</td><td>1</td></tr>\
    <tr><td>Vitamina D</td><td>mcg</td><td>NA</td><td>NA</td><td>NA</td><td>NA</td></tr>\
    <tr><td>Açúcar de adição</td><td>g</td><td>0,00</td><td>0</td><td>0</td><td>0</td></tr>\
    </tbody></table>
    """

    @Test func parsesList() {
        let items = TBCA.parseList(list)
        #expect(items.count == 2)
        #expect(items[0].code == "XXX0001A")
        #expect(items[0].name == "Fruta teste, polpa, in natura, Brasil")
        #expect(items[0].group == "Frutas e derivados")
        #expect(items[0].brand == nil)
        #expect(items[1].name == "Feijão teste, cozido")
        #expect(items[1].brand == "Marca X")
        #expect(TBCA.detailURL(items[0])?.absoluteString == "https://www.tbca.net.br/base-dados/int_composicao_alimentos.php?abc%3D%3D=x1")
    }

    @Test func parsesDetail() throws {
        let d = try #require(TBCA.parseDetail(detail))
        #expect(d.per100g[.kcal] == 100)
        #expect(d.per100g[.carbs] == 12.5)
        #expect(d.per100g[.protein] == 3.25)
        #expect(d.per100g[.fat] == 4)
        #expect(d.per100g[.fiber] == 3.5)
        #expect(d.per100g[.sodium] == 0)
        #expect(d.per100g[.vitaminA] == 4.5)
        #expect(d.per100g[.vitaminD] == nil)
        #expect(d.portions.map(\.grams) == [40, 200, 1200.5])
        #expect(d.portions[0].name == "colher sopa cheia (40 g)")
        #expect(d.portions[1].name == "copo americano duplo (200 ml)")
        #expect(d.portions[2].name.hasPrefix("pedaço/Unidade/Fatia (M)"))
    }

    @Test func foodUsesOwnPortions() throws {
        let item = TBCA.parseList(list)[0]
        let f = TBCA.food(item, try #require(TBCA.parseDetail(detail)))
        #expect(f.id == "tbca-XXX0001A")
        #expect(f.source == .tbca)
        let p = FoodPortions.portions(for: f)
        #expect(p.first?.grams == 40)
        #expect(p.contains(.gram))
        // Mesmo JSON de antes continua lendo (campo novo é opcional).
        let old = try JSONDecoder().decode(Food.self, from: Data(#"{"id":"a","name":"b","source":"taco","per100g":{}}"#.utf8))
        #expect(old.portions == nil)
    }
}
