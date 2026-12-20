// Escolhe as dicas de limpeza, armazenamento e preparo de um alimento (dados em src/data/foodTips.ts).
// O iPhone repete esta regra em FoodTips.swift: mude as duas juntas.

import { FOOD_TIPS, FoodTip } from '../data/foodTips';
import { Food, normalizeSearch } from './foods';

export type { FoodTip, FoodTipKind } from '../data/foodTips';

export const FOOD_TIP_KIND_LABEL: Record<FoodTip['kind'], string> = {
  limpeza: 'Limpeza',
  armazenamento: 'Armazenamento',
  preparo: 'Preparo',
  atencao: 'Atenção',
};

export function tipsFor(food: Pick<Food, 'name' | 'category' | 'kind'>, tips: FoodTip[] = FOOD_TIPS): FoodTip[] {
  if (food.kind === 'supplement' || food.kind === 'recipe') return [];
  const name = normalizeSearch(food.name);
  const first = name.split(' ')[0];
  return tips.filter(({ match }) => {
    const byName = match.first?.includes(first) ?? false;
    const byCategory = food.category ? (match.categories?.includes(food.category) ?? false) : false;
    if (!byName && !byCategory) return false;
    return !(match.none ?? []).some((w) => name.includes(w));
  });
}
