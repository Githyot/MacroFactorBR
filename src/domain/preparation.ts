// Peso cru × pronto: a pessoa pesa o que está no prato, no preparo em que comeu (airfryer, grelhado,
// cozido…), e o app converte para o peso de referência do alimento (o estado em que ele foi cadastrado).
// O fator de rendimento é pronto ÷ cru. Ele só converte água: óleo e tempero ficam para as receitas em lote.
// O mesmo quadro existe no iPhone (HeavyFactorCore/Preparation.swift) e no conector: mude os três juntos.

import { Food, Measure, normalizeSearch } from './foods';

export type PrepKey = 'raw' | 'boiled' | 'roasted' | 'grilled';

export const PREPARATIONS: { key: PrepKey; label: string }[] = [
  { key: 'raw', label: 'cru' },
  { key: 'boiled', label: 'cozido em água' },
  { key: 'roasted', label: 'airfryer/assado' },
  { key: 'grilled', label: 'grelhado/refogado' },
];

export const PREP_LABEL: Record<PrepKey, string> = Object.fromEntries(PREPARATIONS.map((p) => [p.key, p.label])) as Record<PrepKey, string>;

export function isPrepKey(k: unknown): k is PrepKey {
  return k === 'raw' || k === 'boiled' || k === 'roasted' || k === 'grilled';
}

/** Fatores que a pessoa mediu (pesou cru e pronto), por alimento e preparo. */
export type CookingFactors = Record<string, Partial<Record<PrepKey, number>>>;

type Group = 'grain' | 'meat' | 'veg';

// Industrializados, farinhas e pratos prontos não entram (o rótulo já é do produto como se come).
const PROCESSED = /farinha|fecula|farofa|chips|industrializad|nhoque|pure|\bpao\b|bolo|biscoito|empanad|nugget|enlatad|conserva|defumad|presunto|salsicha|mortadela|peito de peru|instantaneo|frit|sopa|creme|\bpo\b|polenta|pamonha|amido/;
const GRAIN = /arroz|macarrao|espaguete|talharim|penne|lasanha|feijao|lentilha|grao de bico|ervilha seca|quinoa/;
const MEAT = /frango|galinha|\bperu\b|carne|patinho|alcatra|contra file|file mignon|maminha|picanha|acem|coxao|musculo|bovin|porco|suin|lombo|pernil|peixe|tilapia|salmao|merluza|pescada|sardinha|camarao|hamburguer|linguica/;
const VEG = /batata|mandioca|aipim|macaxeira|inhame|\bcara\b|abobora|abobrinha|cenoura|beterraba|brocolis|couve flor|berinjela|chuchu|vagem|legume|mandioquinha/;

// Grãos cozidos absorvem água (rendem mais que o cru).
const GRAIN_BOILED: { match: RegExp; factor: number }[] = [
  { match: /arroz/, factor: 2.8 },
  { match: /macarrao|espaguete|talharim|penne|lasanha/, factor: 2.4 },
  { match: /quinoa/, factor: 2.7 },
  { match: /feijao|lentilha|grao de bico|ervilha seca/, factor: 2.5 },
];

function group(food: Pick<Food, 'name' | 'kind' | 'source'>): Group | undefined {
  if ((food.kind && food.kind !== 'food') || food.source === 'recipe') return undefined;
  const name = normalizeSearch(food.name);
  if (PROCESSED.test(name)) return undefined;
  if (GRAIN.test(name)) return 'grain';
  if (MEAT.test(name)) return 'meat';
  if (VEG.test(name)) return 'veg';
  return undefined;
}

/** Em que preparo o alimento foi cadastrado ("Batata, doce, cozida" → cozido; "patinho grelhado" → grelhado). */
export function basePreparation(food: Pick<Food, 'name'>): PrepKey {
  const name = normalizeSearch(food.name);
  if (/cozid|ensopad|escaldad/.test(name)) return 'boiled';
  if (/assad|airfryer|forno|tostad/.test(name)) return 'roasted';
  if (/grelhad|refogad|chapa|braseado|saute/.test(name)) return 'grilled';
  return 'raw';
}

/** Fator padrão (pronto ÷ cru) do preparo para o alimento, ou undefined se não fizer sentido. */
export function defaultFactor(food: Pick<Food, 'name' | 'kind' | 'source'>, prep: PrepKey): number | undefined {
  if (prep === 'raw') return 1;
  const g = group(food);
  if (!g) return undefined;
  const name = normalizeSearch(food.name);
  if (g === 'grain') return prep === 'boiled' ? GRAIN_BOILED.find((r) => r.match.test(name))?.factor : undefined;
  if (g === 'meat') return 0.7;
  // Legumes e tubérculos: cozidos em água quase não mudam; na airfryer perdem uns 30% de água.
  if (prep === 'boiled') return 1;
  if (prep === 'roasted') return 0.7;
  return undefined;
}

/** Fator do preparo: o medido pela pessoa vale mais que o padrão. */
export function prepFactor(food: Food, prep: PrepKey, measured?: Partial<Record<PrepKey, number>>): number | undefined {
  if (prep === 'raw') return 1;
  const own = measured?.[prep];
  if (own && own > 0) return own;
  // Rendimento antigo do cadastro (um só, "cozido"): vale para o preparo principal do alimento.
  if (food.cookingYield && food.cookingYield > 0 && prep === mainPrep(food)) return food.cookingYield;
  return defaultFactor(food, prep);
}

function mainPrep(food: Food): PrepKey {
  return group(food) === 'meat' ? 'grilled' : 'boiled';
}

/** Gramas de referência (como o alimento foi cadastrado) para cada grama pesado pronto nesse preparo. */
export function gramsPerPreparedGram(food: Food, prep: PrepKey, measured?: Partial<Record<PrepKey, number>>): number | undefined {
  const base = basePreparation(food);
  const fb = prepFactor(food, base, measured);
  const fp = prepFactor(food, prep, measured);
  if (!fb || !fp) return undefined;
  return fb / fp;
}

/** Peso pesado no preparo → peso de referência (o que vai para o diário). */
export function referenceGrams(food: Food, prep: PrepKey, grams: number, measured?: Partial<Record<PrepKey, number>>): number | undefined {
  const k = gramsPerPreparedGram(food, prep, measured);
  return k === undefined ? undefined : Math.round(grams * k * 10) / 10;
}

/** Nome da medida: "g pronto – airfryer/assado" ou "g cru". */
export function prepMeasureLabel(prep: PrepKey): string {
  return prep === 'raw' ? 'g cru' : `g pronto – ${PREP_LABEL[prep]}`;
}

/** Acha o preparo pelo nome da medida (para editar um lançamento). */
export function prepFromMeasureLabel(label: string | undefined): PrepKey | undefined {
  return PREPARATIONS.find((p) => prepMeasureLabel(p.key) === label)?.key;
}

/** Preparos que o alimento aceita, com o fator (pronto ÷ cru) e se foi medido. */
export function preparationsFor(food: Food, measured?: Partial<Record<PrepKey, number>>) {
  const base = basePreparation(food);
  const out: { prep: PrepKey; label: string; factor: number; measured: boolean; base: boolean; gramsPerGram: number }[] = [];
  for (const p of PREPARATIONS) {
    const factor = prepFactor(food, p.key, measured);
    const k = gramsPerPreparedGram(food, p.key, measured);
    if (!factor || !k) continue;
    out.push({ prep: p.key, label: p.label, factor, measured: Boolean(measured?.[p.key]), base: p.key === base, gramsPerGram: k });
  }
  // Sem nenhum outro preparo possível, não há o que converter.
  return out.length > 1 ? out : [];
}

/**
 * Medidas "g pronto – …" para pesar o prato pronto. Cada grama pesado vale `grams` gramas de referência.
 * Ficam de fora o preparo em que o alimento foi cadastrado e os que dão o mesmo peso.
 */
export function preparationMeasures(food: Food, measured?: Partial<Record<PrepKey, number>>): Measure[] {
  return preparationsFor(food, measured)
    .filter((p) => !p.base && Math.abs(p.gramsPerGram - 1) > 0.005)
    .map((p) => ({ label: prepMeasureLabel(p.prep), grams: Math.round(p.gramsPerGram * 10000) / 10000 }));
}

/** Fator medido: pesou cru e pronto uma vez. */
export function measuredFactor(rawGrams: number, cookedGrams: number): number | undefined {
  if (!(rawGrams > 0 && cookedGrams > 0)) return undefined;
  return Math.round((cookedGrams / rawGrams) * 1000) / 1000;
}
