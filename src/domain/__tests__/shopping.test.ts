import { describe, expect, it } from '@jest/globals';

import {
  buildShoppingItems,
  closeWeek,
  cookedYield,
  formatBrl,
  groupedItems,
  listTotal,
  priceChange,
  purchaseName,
  regenerateList,
  shoppingCategory,
  unitPrice,
} from '../shopping';

const foods: Record<string, { name: string }> = {
  'taco-488': { name: 'Ovo, de galinha, inteiro, cozido/10minutos' },
  'taco-7': { name: 'Aveia, flocos, crua' },
  maca: { name: 'Maçã sem casca (Red ou verde), crua' },
  whey: { name: 'Whey Protein Concentrado' },
  leite: { name: 'Leite desnatado zero lactose' },
  'taco-594': { name: 'Linhaça, semente' },
  'taco-589': { name: 'Castanha-do-Brasil, crua' },
  'taco-3': { name: 'Arroz, tipo 1, cozido' },
  'taco-410': { name: 'Frango, peito, sem pele, grelhado' },
  'taco-100': { name: 'Brócolis, cozido' },
  'taco-79': { name: 'Alface, lisa, crua' },
  'taco-260': { name: 'Azeite, de oliva, extra virgem' },
  'taco-88': { name: 'Batata, doce, cozida' },
  'taco-377': { name: 'Carne, bovina, patinho, sem gordura, grelhado' },
  'taco-318': { name: 'Sardinha, assada' },
  'taco-256': { name: 'Uva, Itália, crua' },
};

const meals = [
  { id: 'cafe', items: [{ foodId: 'taco-488', grams: 150 }, { foodId: 'taco-7', grams: 50 }, { foodId: 'maca', grams: 150 }, { foodId: 'whey', grams: 30 }, { foodId: 'leite', grams: 250 }, { foodId: 'taco-594', grams: 15 }, { foodId: 'taco-589', grams: 8 }] },
  { id: 'almoco', items: [{ foodId: 'taco-3', grams: 120 }, { foodId: 'taco-410', grams: 130 }, { foodId: 'taco-100', grams: 150 }, { foodId: 'taco-79', grams: 40 }, { foodId: 'taco-260', grams: 7 }] },
  { id: 'jantar', items: [{ foodId: 'taco-88', grams: 220 }, { foodId: 'taco-377', grams: 100 }, { foodId: 'taco-79', grams: 50 }, { foodId: 'taco-256', grams: 120 }] },
  { id: 'sardinha', items: [{ foodId: 'taco-88', grams: 220 }, { foodId: 'taco-318', grams: 110 }, { foodId: 'taco-79', grams: 50 }, { foodId: 'taco-256', grams: 120 }] },
];
const plan = [
  { mealId: 'cafe', times: 7 },
  { mealId: 'almoco', times: 7 },
  { mealId: 'jantar', times: 5 },
  { mealId: 'sardinha', times: 2 },
];

describe('lista de compras', () => {
  it('nomes de compra e seções do mercado', () => {
    expect(purchaseName('Frango, peito, sem pele, grelhado')).toBe('Frango, peito, sem pele');
    expect(purchaseName('Ovo, de galinha, inteiro, cozido/10minutos')).toBe('Ovo, de galinha, inteiro');
    expect(shoppingCategory('Whey Protein Concentrado')).toBe('protein');
    expect(shoppingCategory('Leite desnatado')).toBe('dairy');
    expect(shoppingCategory('Linhaça, semente')).toBe('grains');
    expect(shoppingCategory('Maçã sem casca')).toBe('fruit');
    expect(shoppingCategory('Brócolis')).toBe('veg');
    expect(shoppingCategory('Azeite, de oliva')).toBe('pantry');
    expect(shoppingCategory('Salmão, grelhado')).toBe('protein');
    expect(cookedYield('Arroz, tipo 1, cozido')).toBe(2.8);
    expect(cookedYield('Aveia, flocos, crua')).toBeUndefined();
  });

  it('soma os pratos da semana em peso cru', () => {
    const items = buildShoppingItems(plan, meals, foods);
    const by = Object.fromEntries(items.map((i) => [i.name, i]));
    expect(by['Ovo, de galinha, inteiro']).toMatchObject({ amount: 21, unit: 'un', category: 'protein' });
    expect(by['Arroz, tipo 1']).toMatchObject({ amount: 300, unit: 'g', cookedGrams: 840 });
    expect(by['Frango, peito, sem pele']).toMatchObject({ amount: 1.3, unit: 'kg' }); // 910 g pronto ÷ 0,75
    expect(by['Carne, bovina, patinho, sem gordura']).toMatchObject({ amount: 770, unit: 'g' }); // 500 ÷ 0,65
    expect(by['Sardinha']).toMatchObject({ amount: 280, unit: 'g' }); // 220 ÷ 0,8
    expect(by['Batata, doce']).toMatchObject({ amount: 1.7, unit: 'kg' });
    expect(by['Alface, lisa']).toMatchObject({ amount: 630, unit: 'g', category: 'veg' });
    expect(by['Leite desnatado zero lactose']).toMatchObject({ amount: 2, unit: 'L' });
    expect(by['Castanha-do-Brasil']).toMatchObject({ amount: 60, unit: 'g' });
    expect(by['Whey Protein Concentrado']).toMatchObject({ amount: 210, unit: 'g' });
    expect(groupedItems(regenerateList(undefined, plan, meals, foods, '2026-12-20')).map((g) => g.category.key)).toEqual([
      'protein', 'dairy', 'grains', 'veg', 'fruit', 'pantry',
    ]);
  });

  it('gerar de novo mantém itens à mão, marcados e preços', () => {
    let list = regenerateList(undefined, plan, meals, foods, '2026-12-20');
    list.items['m1'] = { id: 'm1', name: 'Sal', amount: 1, unit: 'kg', category: 'pantry', checked: false, manual: true };
    list.items['gen-arroz-tipo-1'] = { ...list.items['gen-arroz-tipo-1'], checked: true, priceBrl: 6.5 };
    list = regenerateList(list, plan.map((p) => ({ ...p, times: p.mealId === 'sardinha' ? 0 : p.times })), meals, foods, '2026-12-27');
    expect(list.startDate).toBe('2026-12-20');
    expect(list.items['m1']).toBeDefined();
    expect(list.items['gen-arroz-tipo-1']).toMatchObject({ checked: true, priceBrl: 6.5 });
    expect(list.items['gen-sardinha']).toBeUndefined();
    expect(list.plan.map((p) => p.mealId)).toEqual(['cafe', 'almoco', 'jantar']);
  });

  it('preços: total, preço por kg e variação contra a semana anterior', () => {
    expect(unitPrice({ amount: 300, unit: 'g', priceBrl: 6 })).toEqual({ value: 20, per: 'kg' });
    expect(unitPrice({ amount: 21, unit: 'un', priceBrl: 21 })).toEqual({ value: 1, per: 'un' });
    expect(formatBrl(1234.5)).toBe('R$ 1.234,50');
    const list = regenerateList(undefined, plan, meals, foods, '2026-12-13');
    list.items['gen-arroz-tipo-1'].priceBrl = 6; // R$ 20/kg
    list.items['gen-sardinha'].priceBrl = 14;
    expect(listTotal(list.items)).toBe(20);
    const { week, next } = closeWeek(list, '2026-12-20', 'w1');
    expect(week.totalBrl).toBe(20);
    expect(next.items).toEqual({});
    expect(next.plan).toEqual(list.plan);
    const now = regenerateList(next, next.plan, meals, foods, '2026-12-20');
    now.items['gen-arroz-tipo-1'].priceBrl = 6.6; // R$ 22/kg
    expect(priceChange([week], now.items['gen-arroz-tipo-1'])).toEqual({ previous: 20, changePct: 10, per: 'kg' });
  });
});
