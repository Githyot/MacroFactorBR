// Base de alimentos do HeavyFactor (tabela food_catalog no Supabase, migration 0003).
// Junta TACO, produtos do Brasil do Open Food Facts e rótulos conferidos; a busca também traz os
// rótulos que os usuários enviaram (shared_foods). Aqui fica só a conversão, sem rede.

import { Food, FoodSource } from './foods';
import { NUTRIENTS, Nutrients } from './nutrients';

export type CatalogSource = 'taco' | 'off' | 'heavyfactor' | 'shared';

export type CatalogHit = {
  id: string;
  source: CatalogSource;
  barcode: string | null;
  name: string;
  brand: string | null;
  category: string | null;
  per100g: Nutrients;
  serving_grams: number | null;
  serving_description: string | null;
  liquid: boolean;
  status: 'pending' | 'verified' | 'rejected' | string;
};

export const CATALOG_SOURCE_LABEL: Record<CatalogSource, string> = {
  taco: 'TACO',
  off: 'Open Food Facts',
  heavyfactor: 'Rótulo conferido',
  shared: 'Comunidade',
};

// A origem gravada no alimento tem que ser uma que os dois apps (Expo e iPhone) conhecem.
const APP_SOURCE: Record<CatalogSource, FoodSource> = { taco: 'taco', off: 'openfoodfacts', heavyfactor: 'label', shared: 'shared' };
const KEYS = new Set<string>(NUTRIENTS.map((n) => n.key));

/** Ids da base que o app ainda não tem embutidos (a TACO já vem no app). */
export function isCatalogId(id: string): boolean {
  return /^(off|hf|shared)-/.test(id);
}

/** Alimento do app a partir de um item da base. Mantém o id da base para não duplicar entre aparelhos e o Claude. */
export function catalogHitToFood(h: CatalogHit): Omit<Food, 'createdAt'> {
  const per100g: Nutrients = {};
  for (const [k, v] of Object.entries(h.per100g ?? {})) {
    if (KEYS.has(k) && typeof v === 'number' && Number.isFinite(v)) per100g[k as keyof Nutrients] = v;
  }
  return {
    id: h.id,
    name: h.name,
    ...(h.brand ? { brand: h.brand } : {}),
    ...(h.barcode ? { barcode: h.barcode } : {}),
    source: APP_SOURCE[h.source] ?? 'manual',
    kind: 'food',
    ...(h.category ? { category: h.category } : {}),
    per100g,
    ...(h.serving_grams ? { servingGrams: Number(h.serving_grams) } : {}),
    ...(h.serving_description ? { servingDescription: h.serving_description } : {}),
    ...(h.liquid ? { liquid: true } : {}),
    ...(h.source === 'shared'
      ? { sharedId: h.id.replace(/^shared-/, ''), sharedStatus: h.status as Food['sharedStatus'] }
      : {}),
  };
}

/** Tira da lista o que a pessoa já tem (mesmo id ou mesmo código de barras). */
export function newCatalogHits(hits: CatalogHit[], mine: Food[]): CatalogHit[] {
  const ids = new Set(mine.map((f) => f.id));
  const codes = new Set(mine.filter((f) => f.barcode && !f.archived).map((f) => f.barcode!.replace(/^0+/, '')));
  return hits.filter((h) => h.status !== 'rejected' && !ids.has(h.id) && !(h.barcode && codes.has(h.barcode.replace(/^0+/, ''))));
}
