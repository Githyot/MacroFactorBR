import { describe, expect, it } from '@jest/globals';

import { TACO_FOODS } from '../../data/taco';
import { Food } from '../foods';
import {
  basePreparation,
  measuredFactor,
  preparationMeasures,
  preparationsFor,
  prepFromMeasureLabel,
  prepMeasureLabel,
  referenceGrams,
} from '../preparation';
import { recipeFinalWeight, recipePer100g, recipeToFood, recipeTotals } from '../recipes';

const FOODS: Record<string, Food> = Object.fromEntries(TACO_FOODS.map((f) => [f.id, f]));
const BATATA_CRUA = FOODS['taco-89'];
const BATATA_COZIDA = FOODS['taco-88'];
const PATINHO_GRELHADO = FOODS['taco-377'];
const ARROZ_COZIDO = FOODS['taco-3'];

describe('peso cru × pronto por preparo', () => {
  it('descobre o preparo em que o alimento foi cadastrado', () => {
    expect(basePreparation(BATATA_CRUA)).toBe('raw');
    expect(basePreparation(BATATA_COZIDA)).toBe('boiled');
    expect(basePreparation(PATINHO_GRELHADO)).toBe('grilled');
  });

  it('airfryer: 150 g prontos de batata-doce valem 214 g crus (fator padrão 0,70)', () => {
    expect(referenceGrams(BATATA_CRUA, 'roasted', 150)).toBeCloseTo(214.3, 1);
    expect(preparationMeasures(BATATA_CRUA).map((m) => m.label)).toEqual([prepMeasureLabel('roasted')]);
  });

  it('fator medido de 0,70 converte 150 g prontos em 214 g de referência', () => {
    expect(measuredFactor(1800, 1260)).toBe(0.7);
    const f: Food = { ...FOODS['taco-327'] }; // acém moído cru
    expect(Math.round(referenceGrams(f, 'grilled', 150, { grilled: 0.7 })!)).toBe(214);
    // O medido vale mais que o padrão.
    expect(referenceGrams(f, 'grilled', 100, { grilled: 0.5 })).toBe(200);
  });

  it('parte do estado cadastrado, não sempre do cru', () => {
    // Batata-doce cozida (fator 1) pesada da airfryer (0,70): 150 g prontos = 214 g da cozida.
    expect(referenceGrams(BATATA_COZIDA, 'roasted', 150)).toBeCloseTo(214.3, 1);
    // Patinho grelhado pesado grelhado: não muda.
    expect(referenceGrams(PATINHO_GRELHADO, 'grilled', 100)).toBe(100);
    // Pesou cru: 100 g crus viram 70 g do grelhado.
    expect(referenceGrams(PATINHO_GRELHADO, 'raw', 100)).toBe(70);
    expect(preparationMeasures(PATINHO_GRELHADO).map((m) => m.label)).toEqual(['g cru']);
    // Arroz cozido: 100 g crus = 280 g cozidos.
    expect(referenceGrams(ARROZ_COZIDO, 'raw', 100)).toBe(280);
  });

  it('não oferece preparo para o que não se cozinha nem para industrializados', () => {
    expect(preparationsFor(FOODS['taco-53'])).toEqual([]); // pão francês
    expect(preparationsFor(FOODS['taco-90'])).toEqual([]); // batata chips
    expect(preparationMeasures({ ...BATATA_CRUA, kind: 'recipe' })).toEqual([]);
  });

  it('lê o preparo pelo nome da medida', () => {
    expect(prepFromMeasureLabel('g pronto – airfryer/assado')).toBe('roasted');
    expect(prepFromMeasureLabel('g cru')).toBe('raw');
    expect(prepFromMeasureLabel('unidade')).toBeUndefined();
  });
});

describe('receita em lote com peso final', () => {
  const recipe = {
    id: 'r1',
    name: 'Batata-doce airfryer',
    ingredients: [{ foodId: 'taco-89', grams: 1800 }],
    cookedWeightGrams: 1260,
    portions: 8,
    createdAt: '2026-12-20T00:00:00Z',
  };

  it('1.800 g crus, 1.260 g prontos, 8 porções: 157 g por porção com as calorias de 225 g crus', () => {
    const food = recipeToFood(recipe, FOODS);
    expect(food.servingGrams).toBe(158); // 157,5 g
    const perPortion = (food.per100g.kcal ?? 0) * 1.575;
    expect(perPortion).toBeCloseTo(((BATATA_CRUA.per100g.kcal ?? 0) * 1800) / 100 / 8, 3);
  });

  it('157 g prontos somam o mesmo que 224 g de batata crua', () => {
    const per100 = recipePer100g(recipe, FOODS);
    const raw = (157 / 1260) * 1800;
    expect(((per100.kcal ?? 0) * 157) / 100).toBeCloseTo(((BATATA_CRUA.per100g.kcal ?? 0) * raw) / 100, 6);
  });

  it('sem peso final usa a soma crua; editar o peso final recalcula', () => {
    const noCooked = { ...recipe, cookedWeightGrams: undefined };
    expect(recipeFinalWeight(noCooked)).toBe(1800);
    const total = recipeTotals(recipe, FOODS).kcal ?? 0;
    expect(recipePer100g({ ...recipe, cookedWeightGrams: 1200 }, FOODS).kcal).toBeCloseTo((total / 1200) * 100, 6);
  });
});
