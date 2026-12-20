import { describe, expect, it } from '@jest/globals';

import { CatalogHit, catalogHitToFood, isCatalogId, newCatalogHits } from '../foodCatalog';
import { Food } from '../foods';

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
