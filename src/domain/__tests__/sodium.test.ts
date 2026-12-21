import { describe, expect, it } from '@jest/globals';

import { DiaryEntry, Food } from '../foods';
import { microTargets } from '../micros';
import { saltGrams, SODIUM_LIMIT_DEFAULT, sodiumDay, sodiumLimit, sodiumStatus } from '../sodium';

const food = (id: string, per100g: Food['per100g']): Food => ({ id, name: id, source: 'manual', per100g, createdAt: '2026-12-21T00:00:00Z' });
const entry = (foodId: string, grams: number): DiaryEntry => ({ id: `${foodId}-${grams}`, date: '2026-12-21', meal: 'lunch', foodId, grams });

const foods: Record<string, Food> = {
  pao: food('pao', { kcal: 300, sodium: 648 }),
  presunto: food('presunto', { kcal: 94, sodium: 1039 }),
  arroz: food('arroz', { kcal: 128, sodium: 1 }),
  rotulo: food('rotulo', { kcal: 200 }),
  agua: food('agua', { kcal: 0 }),
};

describe('sódio do dia', () => {
  it('soma, converte em sal e ordena as fontes', () => {
    const d = sodiumDay([entry('pao', 100), entry('presunto', 50), entry('arroz', 200), entry('pao', 50)], foods, 2000);
    expect(d.mg).toBeCloseTo(648 * 1.5 + 519.5 + 2, 5);
    expect(d.saltG).toBeCloseTo((d.mg * 2.5) / 1000, 5);
    expect(d.sources.map((s) => s.foodId)).toEqual(['pao', 'presunto', 'arroz']);
    expect(d.sources[0].mg).toBeCloseTo(972, 5);
    expect(d.status).toBe('ok');
    expect(d.leftMg).toBeCloseTo(2000 - d.mg, 5);
  });

  it('acusa alimento com caloria sem dado de sódio, mas não a água', () => {
    const d = sodiumDay([entry('rotulo', 80), entry('agua', 500), entry('arroz', 100)], foods);
    expect(d.missing).toEqual([{ foodId: 'rotulo', name: 'rotulo', grams: 80 }]);
    expect(d.limitMg).toBe(SODIUM_LIMIT_DEFAULT);
  });

  it('passa do limite e soma suplementos', () => {
    const d = sodiumDay([entry('presunto', 200)], foods, 1500, 100);
    expect(d.mg).toBeCloseTo(2178, 5);
    expect(d.status).toBe('over');
    expect(d.leftMg).toBe(0);
  });

  it('limite válido ou padrão', () => {
    expect(sodiumLimit(2300)).toBe(2300);
    expect(sodiumLimit(1499.6)).toBe(1500);
    expect(sodiumLimit(200)).toBe(2000);
    expect(sodiumLimit(undefined)).toBe(2000);
    expect(sodiumLimit('2300')).toBe(2000);
    expect(saltGrams(2000)).toBe(5);
    expect(sodiumStatus(1500, 2000)).toBe('near');
    expect(sodiumStatus(1000, 2000)).toBe('ok');
  });

  it('micronutrientes usam o limite escolhido', () => {
    expect(microTargets('male', 30).find((t) => t.key === 'sodium')!.target).toBe(2000);
    expect(microTargets('male', 30, 2300).find((t) => t.key === 'sodium')!.target).toBe(2300);
  });
});
