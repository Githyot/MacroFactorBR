import { describe, expect, it } from '@jest/globals';

import { TACO_ROWS } from '../../data/tacoFull';
import { microTargets, TRACKED_MICROS } from '../micros';
import { DAILY_REFERENCE, LEGACY_SWIFT_NUTRIENT_KEYS, NUTRIENT_BY_KEY, NUTRIENTS } from '../nutrients';
import { offToFoodDraft } from '../openFoodFacts';

describe('micronutrientes novos', () => {
  it('toda chave acompanhada tem rótulo, unidade e meta', () => {
    const targets = new Set(microTargets('male', 30).map((t) => t.key));
    for (const k of TRACKED_MICROS) {
      expect(NUTRIENT_BY_KEY[k]).toBeDefined();
      expect(targets.has(k)).toBe(true);
    }
    expect(DAILY_REFERENCE.phosphorus).toBe(700);
    expect(DAILY_REFERENCE.folate).toBe(400);
  });

  it('as chaves antigas do iPhone continuam todas na lista', () => {
    const keys = new Set(NUTRIENTS.map((n) => n.key));
    for (const k of LEGACY_SWIFT_NUTRIENT_KEYS) expect(keys.has(k)).toBe(true);
    expect(LEGACY_SWIFT_NUTRIENT_KEYS).not.toContain('phosphorus');
  });

  it('a TACO traz fósforo, vitaminas B e ômegas', () => {
    const sardinha = TACO_ROWS.find((r) => /^Sardinha, assada/.test(r.name))!;
    expect(sardinha.per100g.phosphorus).toBeGreaterThan(400);
    expect(sardinha.per100g.epaDha).toBeGreaterThan(0);
    const feijao = TACO_ROWS.find((r) => /^Feijão, carioca, cozido/.test(r.name))!;
    expect(feijao.per100g.thiamin).toBeDefined();
  });

  it('o Open Food Facts converte gramas para mg e µg', () => {
    const d = offToFoodDraft({
      product_name: 'Cereal',
      nutriments: { proteins_100g: 8, carbohydrates_100g: 75, fat_100g: 2, 'energy-kcal_100g': 370, 'vitamin-b9_100g': 0.0002, 'vitamin-b6_100g': 0.0014, selenium_100g: 0.00001, 'omega-3-fat_100g': 0.3 },
    })!;
    expect(d.per100g.folate).toBe(200);
    expect(d.per100g.vitaminB6).toBe(1.4);
    expect(d.per100g.selenium).toBe(10);
    expect(d.per100g.omega3).toBe(0.3);
  });
});
