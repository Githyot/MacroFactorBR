// Whey como reserva de proteína: no fim do dia, se a comida não bateu a meta de proteína, o app sugere
// uma dose de whey (em medidas práticas) para cobrir o que falta. O whey não entra nas refeições fixas.
// A mesma conta existe no iPhone (HeavyFactorCore/ProteinTopUp.swift) e no conector (get_protein_gap).

import { DiaryEntry, Food, Meal, normalizeSearch } from './foods';

/** Configuração da sugestão (campo proteinTopUp do estado, igual no Expo e no iPhone). */
export type ProteinTopUpSettings = {
  /** Desligado = nunca sugere. Padrão: ligado. */
  enabled?: boolean;
  /** Horário da checagem, "HH:MM". Padrão: 20:00. */
  checkTime?: string;
  /** Whey escolhido. Sem escolha, o app usa o whey cadastrado com mais proteína. */
  foodId?: string;
  /** Só sugere quando faltar mais que isto de proteína (g). Padrão: 10. */
  minGapG?: number;
  /** Dias em que a pessoa tocou "Hoje não" (AAAA-MM-DD; só os mais recentes ficam). */
  dismissed?: string[];
};

export const TOP_UP_DEFAULTS = { enabled: true, checkTime: '20:00', minGapG: 10 } as const;
/** Medida prática: 1 dose (dosador) = 30 g de pó; o passo é meia dose. */
export const SCOOP_G = 30;
export const HALF_SCOOP_G = 15;
export const MAX_SCOOPS = 2;
/** Teto de proteína numa reposição: acima disso o dia ficou muito abaixo e o whey não resolve. */
export const MAX_TOP_UP_PROTEIN_G = 40;
/** A refeição em que a dose é registrada. */
export const TOP_UP_MEAL: Meal = 'supper';
/** Registrar estas refeições conta como "registrei a última refeição". */
export const LAST_MEALS: Meal[] = ['dinner', 'supper'];
const KEEP_DISMISSED = 14;

export type ResolvedTopUpSettings = { enabled: boolean; checkTime: string; foodId?: string; minGapG: number; dismissed: string[] };

export function topUpSettings(s: ProteinTopUpSettings | undefined): ResolvedTopUpSettings {
  const time = typeof s?.checkTime === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(s.checkTime) ? s.checkTime : TOP_UP_DEFAULTS.checkTime;
  const gap = typeof s?.minGapG === 'number' && s.minGapG >= 0 && s.minGapG <= 100 ? s.minGapG : TOP_UP_DEFAULTS.minGapG;
  return {
    enabled: s?.enabled !== false,
    checkTime: time,
    foodId: s?.foodId || undefined,
    minGapG: gap,
    dismissed: Array.isArray(s?.dismissed) ? s.dismissed.filter((d) => typeof d === 'string') : [],
  };
}

/** Marca "Hoje não" num dia, guardando só os dias mais recentes. */
export function dismissTopUp(s: ProteinTopUpSettings | undefined, date: string): ProteinTopUpSettings {
  const days = [...new Set([...(s?.dismissed ?? []), date])].sort().slice(-KEEP_DISMISSED);
  return { ...(s ?? {}), dismissed: days };
}

const WHEY = /\bwhey\b|proteina do soro|soro de leite/;

/** Pó de whey (não bebida pronta): tem que ter bastante proteína por 100 g. */
export function isWheyPowder(f: Pick<Food, 'name' | 'per100g' | 'archived' | 'liquid'>): boolean {
  if (f.archived || f.liquid) return false;
  return WHEY.test(normalizeSearch(f.name)) && (f.per100g.protein ?? 0) >= 50;
}

/** Wheys que a pessoa pode escolher: os cadastrados na conta primeiro, depois os genéricos. */
export function wheyOptions(foods: Record<string, Food>, customIds: Set<string> = new Set()): Food[] {
  return Object.values(foods)
    .filter(isWheyPowder)
    .sort((a, b) => Number(customIds.has(b.id)) - Number(customIds.has(a.id)) || (b.per100g.protein ?? 0) - (a.per100g.protein ?? 0) || a.name.localeCompare(b.name));
}

/** O whey escolhido nas configurações ou, sem escolha, o melhor da lista. */
export function pickWhey(s: ProteinTopUpSettings | undefined, foods: Record<string, Food>, customIds?: Set<string>): Food | undefined {
  const id = s?.foodId;
  if (id && foods[id] && !foods[id].archived) return foods[id];
  return wheyOptions(foods, customIds)[0];
}

export function doseLabel(grams: number): string {
  const halves = Math.round(grams / HALF_SCOOP_G);
  const whole = Math.floor(halves / 2);
  const half = halves % 2 === 1;
  const words = whole === 0 ? 'meia dose' : `${whole} dose${whole > 1 ? 's' : ''}${half ? ' e meia' : ''}`;
  return `${words} (${grams} g)`;
}

/** Maior dose (múltiplo de meia dose, até 2 doses) que não passa do teto de proteína (com 5% de folga). */
export function maxDoseGrams(proteinPer100g: number): number {
  const frac = proteinPer100g / 100;
  let g = MAX_SCOOPS * SCOOP_G;
  while (g > HALF_SCOOP_G && g * frac > MAX_TOP_UP_PROTEIN_G * 1.05) g -= HALF_SCOOP_G;
  return g;
}

export type TopUpDose = {
  grams: number;
  label: string;
  protein: number;
  kcal: number;
  /** Calorias do dia com a dose. */
  kcalAfter: number;
  /** A dose faz passar da meta de calorias. */
  overKcal: boolean;
  /** Proteína que ainda falta depois da dose (0 se cobre). */
  remainingGap: number;
};

export type TopUpSuggestion = TopUpDose & { status: 'suggest' | 'far_below'; gap: number };
export type TopUpResult = { status: 'met' | 'small' | 'no_whey'; gap: number } | TopUpSuggestion;

export function hasDose(r: TopUpResult): r is TopUpSuggestion {
  return r.status === 'suggest' || r.status === 'far_below';
}

export type TopUpInput = {
  eatenProtein: number;
  eatenKcal: number;
  targetProtein: number;
  targetKcal: number;
  whey?: Pick<Food, 'per100g'>;
  minGapG?: number;
};

const r1 = (n: number) => Math.round(n * 10) / 10;

/**
 * Quanto falta de proteína e a dose de whey para cobrir.
 * - met: bateu a meta; small: falta até o limite (padrão 10 g), não vale sugerir.
 * - suggest: dose em meias doses (15 g de pó), arredondada para o mais perto.
 * - far_below: falta mais que o teto (~40 g); a dose é a máxima e o app avisa que o dia ficou muito abaixo.
 */
export function proteinTopUp(i: TopUpInput): TopUpResult {
  const gap = r1(Math.max(0, i.targetProtein - i.eatenProtein));
  if (gap <= 0) return { status: 'met', gap: 0 };
  if (gap <= (i.minGapG ?? TOP_UP_DEFAULTS.minGapG)) return { status: 'small', gap };
  const p100 = i.whey?.per100g.protein ?? 0;
  if (!i.whey || p100 <= 0) return { status: 'no_whey', gap };
  const max = maxDoseGrams(p100);
  const needed = (gap * 100) / p100;
  const grams = Math.min(max, Math.max(HALF_SCOOP_G, Math.round(needed / HALF_SCOOP_G) * HALF_SCOOP_G));
  const protein = r1((p100 * grams) / 100);
  const kcal = Math.round(((i.whey.per100g.kcal ?? 0) * grams) / 100);
  const kcalAfter = Math.round(i.eatenKcal + kcal);
  return {
    status: gap > MAX_TOP_UP_PROTEIN_G ? 'far_below' : 'suggest',
    gap,
    grams,
    label: doseLabel(grams),
    protein,
    kcal,
    kcalAfter,
    overKcal: i.targetKcal > 0 && kcalAfter > i.targetKcal,
    remainingGap: r1(Math.max(0, gap - protein)),
  };
}

/** "HH:MM" → minutos do dia. */
export function minutesOf(time: string): number {
  const [h, m] = time.split(':').map(Number);
  return h * 60 + m;
}

/**
 * Hora de checar: depois do horário configurado, ou já com o jantar/ceia registrado.
 * Só para hoje, com a sugestão ligada e sem "Hoje não".
 */
export function topUpDue(s: ProteinTopUpSettings | undefined, date: string, today: string, nowMinutes: number, dayEntries: Pick<DiaryEntry, 'meal'>[]): boolean {
  const c = topUpSettings(s);
  if (!c.enabled || date !== today || c.dismissed.includes(date)) return false;
  return nowMinutes >= minutesOf(c.checkTime) || dayEntries.some((e) => LAST_MEALS.includes(e.meal));
}
