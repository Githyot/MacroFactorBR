import { describe, expect, it } from '@jest/globals';

import { CatalogHit, catalogHitToFood, isCatalogId, newCatalogHits } from '../foodCatalog';
import { Food } from '../foods';
import { edibleFraction, measuresFor, WHOLE_FRUIT_LABEL } from '../measures';

const leite: CatalogHit = {
  id: 'off-7898080640611',
  source: 'off',
  barcode: '7898080640611',
  name: 'Leite UHT integral',
  brand: 'Italac',
  category: null,
  per100g: { kcal: 59, protein: 3.1, carbs: 4.8, fat: 3, sodium: 55, inventado: 1 } as CatalogHit['per100g'],
  serving_grams: 200,
  serving_description: '1 copo (200 ml)',
  liquid: true,
  status: 'verified',
};

describe('base de alimentos', () => {
  it('converte item da base em alimento do app com o mesmo id', () => {
    const f = catalogHitToFood(leite);
    expect(f).toMatchObject({ id: leite.id, source: 'openfoodfacts', brand: 'Italac', barcode: leite.barcode, servingGrams: 200, liquid: true });
    expect(f.per100g).toEqual({ kcal: 59, protein: 3.1, carbs: 4.8, fat: 3, sodium: 55 });
  });

  it('rótulo de usuário guarda o id da base compartilhada', () => {
    const f = catalogHitToFood({ ...leite, id: 'shared-abc', source: 'shared', status: 'pending', liquid: false });
    expect(f).toMatchObject({ source: 'shared', sharedId: 'abc', sharedStatus: 'pending' });
    expect(f.liquid).toBeUndefined();
  });

  it('esconde o que a pessoa já tem, pelo id ou pelo código de barras', () => {
    const mine = { id: 'x', name: 'Leite', barcode: '07898080640611', source: 'label', per100g: {}, createdAt: '' } as Food;
    const outro = { ...leite, id: 'off-1', barcode: '1' };
    expect(newCatalogHits([leite, outro], [mine]).map((h) => h.id)).toEqual(['off-1']);
    expect(newCatalogHits([leite], [{ ...mine, archived: true }])).toHaveLength(1);
  });

  it('reconhece ids da base', () => {
    expect(isCatalogId('off-123')).toBe(true);
    expect(isCatalogId('shared-u')).toBe(true);
    expect(isCatalogId('taco-1')).toBe(false);
  });
});

describe('fruta pesada com casca', () => {
  const food = (name: string) => ({ id: name, name, source: 'taco', per100g: {}, createdAt: '' }) as Food;
  it('desconta a casca das frutas frescas', () => {
    expect(edibleFraction(food('Banana, prata, crua'))).toBe(0.71);
    expect(edibleFraction(food('Banana, maçã, crua'))).toBe(0.71);
    expect(edibleFraction(food('Maçã, Fuji, com casca, crua'))).toBe(0.9);
    expect(measuresFor(food('Abacaxi, cru'))).toContainEqual({ label: WHOLE_FRUIT_LABEL, grams: 0.51 });
  });
  it('não vale para suco, doce, polpa ou outros alimentos', () => {
    for (const n of ['Laranja, pêra, suco', 'Banana, doce em barra', 'Abacaxi, polpa, congelada', 'Arroz, tipo 1, cozido', 'Maca peruana em pó']) {
      expect(edibleFraction(food(n))).toBeUndefined();
    }
  });
});
