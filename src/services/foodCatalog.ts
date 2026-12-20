// Consulta a base de alimentos do HeavyFactor no Supabase (funções search_food_catalog e food_by_barcode).
// Sem backend configurado ou sem internet, devolve undefined e o app segue com o que tem.

import { CatalogHit } from '../domain/foodCatalog';
import { supabase } from './supabase';

export async function searchCatalog(query: string, limit = 20): Promise<CatalogHit[] | undefined> {
  if (!supabase || query.trim().length < 2) return undefined;
  const { data, error } = await supabase.rpc('search_food_catalog', { q: query.trim(), max_results: limit });
  if (error) return undefined;
  return (data ?? []) as CatalogHit[];
}

export async function catalogByBarcode(code: string): Promise<CatalogHit[] | undefined> {
  if (!supabase) return undefined;
  const { data, error } = await supabase.rpc('food_by_barcode', { code });
  if (error) return undefined;
  return (data ?? []) as CatalogHit[];
}
