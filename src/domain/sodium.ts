// Sódio do dia: total em mg, equivalente em sal, comparação com o limite (teto, não meta),
// de onde ele veio e quais alimentos do dia não informam sódio (o total fica subestimado).
// Mesma conta no iPhone (HeavyFactorCore/Sodium.swift) e no conector (get_sodium).

import { DiaryEntry, entryNutrients, Food } from './foods';

/** OMS (2012) e valor diário da ANVISA (IN 75/2020): menos de 2 g de sódio por dia (5 g de sal). */
export const SODIUM_LIMIT_DEFAULT = 2000;
export const SODIUM_LIMIT_MIN = 1000;
export const SODIUM_LIMIT_MAX = 5000;

/** Opções do app: 1.500 (ideal da American Heart Association), 2.000 (OMS/ANVISA) e 2.300 (teto das Academias dos EUA, 2019). */
export const SODIUM_LIMIT_OPTIONS: { mg: number; label: string }[] = [
  { mg: 1500, label: '1.500 mg (ideal, AHA)' },
  { mg: 2000, label: '2.000 mg (OMS e ANVISA)' },
  { mg: 2300, label: '2.300 mg (máximo, EUA)' },
];

/** Sal de cozinha (NaCl) tem ~40% de sódio: 1 g de sódio = 2,5 g de sal. */
export const SALT_PER_SODIUM = 2.5;

/** Limite válido (inteiro entre 1.000 e 5.000 mg); qualquer outra coisa vira o padrão. */
export function sodiumLimit(value: unknown): number {
  const n = typeof value === 'number' ? Math.round(value) : NaN;
  return Number.isFinite(n) && n >= SODIUM_LIMIT_MIN && n <= SODIUM_LIMIT_MAX ? n : SODIUM_LIMIT_DEFAULT;
}

export function saltGrams(sodiumMg: number): number {
  return (sodiumMg * SALT_PER_SODIUM) / 1000;
}

export type SodiumStatus = 'ok' | 'near' | 'over';

export type SodiumSource = { foodId: string; name: string; mg: number; pct: number };

export type SodiumDay = {
  mg: number;
  saltG: number;
  limitMg: number;
  /** Fração do limite (1 = no limite). */
  ratio: number;
  /** Quanto ainda cabe até o limite (0 quando passou). */
  leftMg: number;
  status: SodiumStatus;
  /** Alimentos do dia que mais trouxeram sódio, do maior para o menor (somando os lançamentos do mesmo alimento). */
  sources: SodiumSource[];
  /** Alimentos com calorias que não informam sódio: o total do dia pode estar abaixo do real. */
  missing: { foodId: string; name: string; grams: number }[];
};

/** Perto do limite a partir de 75%, como o açúcar adicionado. */
export function sodiumStatus(mg: number, limit: number): SodiumStatus {
  if (limit <= 0) return 'ok';
  if (mg > limit) return 'over';
  return mg / limit >= 0.75 ? 'near' : 'ok';
}

export function sodiumDay(
  entries: DiaryEntry[],
  foods: Record<string, Food>,
  limit: number = SODIUM_LIMIT_DEFAULT,
  /** Sódio de suplementos tomados no dia (mg), se houver. */
  fromSupplementsMg = 0,
): SodiumDay {
  const byFood = new Map<string, SodiumSource>();
  const missing = new Map<string, { foodId: string; name: string; grams: number }>();
  let mg = 0;
  for (const e of entries) {
    const f = foods[e.foodId];
    if (!f || !(e.grams > 0)) continue;
    const v = entryNutrients(e, f).sodium;
    if (v === undefined) {
      // Água, café puro e afins não têm caloria nem sódio relevante: não contam como dado faltando.
      if ((f.per100g.kcal ?? 0) > 0) {
        const m = missing.get(f.id) ?? { foodId: f.id, name: f.name, grams: 0 };
        m.grams += e.grams;
        missing.set(f.id, m);
      }
      continue;
    }
    mg += v;
    if (v <= 0) continue;
    const s = byFood.get(f.id) ?? { foodId: f.id, name: f.name, mg: 0, pct: 0 };
    s.mg += v;
    byFood.set(f.id, s);
  }
  mg += Math.max(0, fromSupplementsMg);
  const sources = [...byFood.values()]
    .map((s) => ({ ...s, pct: mg > 0 ? s.mg / mg : 0 }))
    .sort((a, b) => b.mg - a.mg);
  return {
    mg,
    saltG: saltGrams(mg),
    limitMg: limit,
    ratio: limit > 0 ? mg / limit : 0,
    leftMg: Math.max(0, limit - mg),
    status: sodiumStatus(mg, limit),
    sources,
    missing: [...missing.values()].sort((a, b) => b.grams - a.grams),
  };
}
