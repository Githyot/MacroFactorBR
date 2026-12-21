// Ferramentas do conector do Claude. Cada uma lê ou altera o estado do app (o mesmo JSON que o app
// sincroniza na tabela user_state). As contas usam a lógica do app, empacotada em domain.generated.js.
//
// O estado pode vir do app Expo (Android, web, desktop) ou do app de iPhone em Swift. Os formatos são
// quase iguais; as diferenças tratadas aqui: trainingDays (objeto no Expo, lista no Swift),
// birthDate (AAAA-MM-DD no Expo, data ISO completa no Swift) e o campo uid que o Swift exige nos
// exercícios de rotinas e treinos. Nutrientes: o iPhone anterior aos micros novos (fósforo, B1…, ômegas)
// recusa chave desconhecida; o app novo envia nutrientFormat 2 (veja nutrientKeysFor).

import * as Domain from './domain.generated.js';
import { explainSwiftTargets, swiftTargets } from './swiftCoach.ts';

// deno-lint-ignore no-explicit-any
export type AppState = Record<string, any>;
// deno-lint-ignore no-explicit-any
type Json = any;
// O pacote gerado é JavaScript puro; os tipos de verdade estão em src/domain.
const D: Json = Domain;

export type ToolContext = {
  /** Data de hoje no fuso do usuário (AAAA-MM-DD). */
  today: string;
  /** Fuso do usuário (padrão: America/Sao_Paulo). */
  timeZone?: string;
  /** Hora atual em ISO, sem milissegundos (o app de iPhone não lê milissegundos). */
  nowIso: string;
  newId: () => string;
  /** O que a ferramenta buscou antes na base de alimentos (prefetch), quando há base. */
  prefetched?: Json;
};

export class ToolError extends Error {}

/** Um alimento da base do HeavyFactor (tabela food_catalog + rótulos compartilhados, no Supabase). */
export type CatalogHit = {
  id: string;
  source: 'taco' | 'off' | 'heavyfactor' | 'shared';
  barcode: string | null;
  name: string;
  brand: string | null;
  category: string | null;
  per100g: Json;
  serving_grams: number | null;
  serving_description: string | null;
  liquid: boolean;
  status: string;
};

/** Acesso à base de alimentos (lido com o token do usuário). */
export type CatalogApi = {
  search: (query: string, limit: number) => Promise<CatalogHit[]>;
  byBarcode: (code: string) => Promise<CatalogHit[]>;
  items: (ids: string[]) => Promise<CatalogHit[]>;
};

type ToolDef = {
  name: string;
  title: string;
  description: string;
  inputSchema: Json;
  readOnly: boolean;
  destructive?: boolean;
  /** Consulta a base de alimentos antes de rodar; o resultado chega em ctx.prefetched. */
  prefetch?: (args: Json, catalog: CatalogApi) => Promise<Json>;
  run: (state: AppState, args: Json, ctx: ToolContext) => Json;
};

const MEAL_KEYS = ['breakfast', 'lunch', 'snack', 'dinner', 'supper'];
const MEAL_LABEL: Record<string, string> = Object.fromEntries(D.MEALS.map((m: Json) => [m.key, m.label]));
const DATE = { type: 'string', pattern: '^\\d{4}-\\d{2}-\\d{2}$', description: 'Data no formato AAAA-MM-DD' };
const MAX_RANGE_DAYS = 92;

// ---------- utilidades ----------

const r1 = (n: number | undefined) => (n === undefined || Number.isNaN(n) ? undefined : Math.round(n * 10) / 10);
const r0 = (n: number | undefined) => (n === undefined || Number.isNaN(n) ? undefined : Math.round(n));

function isDate(s: unknown): s is string {
  return typeof s === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(Date.parse(`${s}T12:00:00Z`));
}

export function addDays(iso: string, days: number): string {
  const d = new Date(`${iso}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

function daysBetween(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T12:00:00Z`) - Date.parse(`${a}T12:00:00Z`)) / 86_400_000);
}

/** Intervalo de datas validado (padrão: últimos `defaultDays` dias até hoje). */
function range(args: Json, ctx: ToolContext, defaultDays: number): [string, string] {
  const end = args.end_date ?? args.date ?? ctx.today;
  const start = args.start_date ?? args.date ?? addDays(end, -(defaultDays - 1));
  if (!isDate(start) || !isDate(end)) throw new ToolError('Datas devem estar no formato AAAA-MM-DD.');
  if (start > end) throw new ToolError('start_date precisa ser antes de end_date.');
  if (daysBetween(start, end) >= MAX_RANGE_DAYS) throw new ToolError(`Peça no máximo ${MAX_RANGE_DAYS} dias por vez.`);
  return [start, end];
}

function macros(n: Json) {
  return { kcal: r0(n.kcal ?? 0), protein: r1(n.protein ?? 0), carbs: r1(n.carbs ?? 0), fat: r1(n.fat ?? 0), fiber: r1(n.fiber) };
}

/** Linhas do rótulo além dos macros (açúcares totais e adicionados, gorduras e sódio), só as que o alimento tem. */
function labelOut(n: Json) {
  return {
    ...macros(n),
    sugars: r1(n.sugars),
    added_sugars: r1(n.addedSugars),
    saturated_fat: r1(n.saturatedFat),
    trans_fat: r1(n.transFat),
    sodium_mg: r0(n.sodium),
  };
}

/** Perfil no formato do app Expo (o Swift guarda birthDate como data ISO completa). */
function normalizedProfile(state: AppState): Json | undefined {
  const p = state.profile;
  if (!p) return undefined;
  return { ...p, birthDate: typeof p.birthDate === 'string' ? p.birthDate.slice(0, 10) : p.birthDate };
}

function trainingDaySet(state: AppState): Set<string> {
  const t = state.trainingDays;
  if (Array.isArray(t)) return new Set(t);
  return new Set(Object.entries(t ?? {}).filter(([, v]) => v).map(([k]) => k));
}

/** Alimentos que o diário pode referenciar: TACO + cadastrados + receitas. */
function allFoods(state: AppState): Record<string, Json> {
  const foods: Record<string, Json> = {};
  for (const f of D.TACO_FOODS) foods[f.id] = f;
  for (const f of Object.values(state.customFoods ?? {}) as Json[]) foods[f.id] = f;
  for (const r of Object.values(state.recipes ?? {}) as Json[]) {
    try {
      const f = D.recipeToFood(r, foods);
      foods[f.id] = f;
    } catch {
      // receita incompleta: fica fora
    }
  }
  return foods;
}

// ---------- base de alimentos do HeavyFactor ----------

const CATALOG_SOURCE_LABEL: Record<string, string> = {
  taco: 'TACO',
  off: 'Open Food Facts',
  heavyfactor: 'Rótulo conferido (HeavyFactor)',
  shared: 'Rótulo enviado por usuários',
};
/** Origem gravada no alimento da conta (só valores que os dois apps conhecem). */
const CATALOG_TO_APP_SOURCE: Record<string, string> = { taco: 'taco', off: 'openfoodfacts', heavyfactor: 'label', shared: 'shared' };

/** Ids da base que ainda não estão na conta (o resto o app já conhece). */
export function isCatalogId(id: unknown): id is string {
  return typeof id === 'string' && /^(off|hf|shared)-/.test(id);
}

/** Todos os food_id citados nos argumentos (food_id, items[].food_id, ingredients[].food_id). */
export function referencedFoodIds(args: Json): string[] {
  const out = new Set<string>();
  const visit = (v: Json) => {
    if (Array.isArray(v)) v.forEach(visit);
    else if (v && typeof v === 'object') {
      for (const [k, x] of Object.entries(v)) {
        if (k === 'food_id' && typeof x === 'string') out.add(x);
        else visit(x);
      }
    }
  };
  visit(args);
  return [...out];
}

function cleanPer100g(p: Json): Json {
  const out: Json = {};
  for (const [k, v] of Object.entries(p ?? {})) if (D.NUTRIENTS.some((n: Json) => n.key === k) && typeof v === 'number' && Number.isFinite(v)) out[k] = v;
  return out;
}

/** Alimento da base no formato do app desta conta (o mesmo id da base, para não duplicar). */
export function catalogFoodForState(state: AppState, hit: CatalogHit, nowIso: string): Json {
  const swift = isSwiftState(state);
  return {
    id: hit.id,
    name: hit.name,
    ...(hit.brand ? { brand: hit.brand } : {}),
    ...(hit.barcode ? { barcode: hit.barcode } : {}),
    source: CATALOG_TO_APP_SOURCE[hit.source] ?? 'manual',
    kind: 'food',
    ...(hit.category ? { category: hit.category } : {}),
    per100g: cleanPer100g(hit.per100g),
    ...(hit.serving_grams ? { servingGrams: Number(hit.serving_grams) } : {}),
    ...(hit.serving_description ? { servingDescription: hit.serving_description } : {}),
    // Campos só do app Expo (o iPhone ignoraria e apagaria no próximo envio).
    ...(!swift && hit.liquid ? { liquid: true } : {}),
    ...(!swift && hit.source === 'shared' ? { sharedId: hit.id.replace(/^shared-/, ''), sharedStatus: hit.status } : {}),
    createdAt: nowIso,
  };
}

/** Copia para a conta os alimentos da base citados numa escrita (ex.: log_foods com id off-…). */
export function adoptCatalogFoods(state: AppState, hits: CatalogHit[], nowIso: string): string[] {
  const known = allFoods(state);
  const added: string[] = [];
  for (const h of hits) {
    if (known[h.id] || h.status === 'rejected') continue;
    const food = catalogFoodForState(state, h, nowIso);
    if (!food.per100g.kcal && food.per100g.kcal !== 0) continue;
    state.customFoods = { ...(state.customFoods ?? {}), [food.id]: food };
    added.push(food.id);
  }
  return added;
}

function catalogOut(h: CatalogHit) {
  return {
    id: h.id,
    name: h.name,
    brand: h.brand ?? undefined,
    barcode: h.barcode ?? undefined,
    source: CATALOG_SOURCE_LABEL[h.source] ?? h.source,
    ...(h.source === 'shared' && h.status !== 'verified' ? { note: 'Rótulo ainda não conferido por outros usuários: confira com a embalagem.' } : {}),
    per100g: labelOut(h.per100g ?? {}),
    ...(macroKcalCheck(h.per100g ?? {}).warning ? { warning: macroKcalCheck(h.per100g ?? {}).warning } : {}),
    serving: h.serving_grams ? { grams: Number(h.serving_grams), description: h.serving_description ?? undefined } : undefined,
    liquid: h.liquid || undefined,
  };
}

const CATALOG_DOWN = 'A base de alimentos do HeavyFactor não respondeu agora; mostrei só os alimentos da conta.';

function entriesByDate(state: AppState): Record<string, Json[]> {
  const out: Record<string, Json[]> = {};
  for (const e of (state.entries ?? []) as Json[]) (out[e.date] ??= []).push(e);
  return out;
}

/**
 * Metas como a tela do app mostra. Expo: gasto adaptativo quando há dados, senão a fórmula (computeTargets).
 * iPhone: coach semanal (metas do último check-in; antes dele, o gasto que aprende com diário e peso).
 */
function targetsFor(state: AppState, ctx: ToolContext, foods = allFoods(state)) {
  const profile = normalizedProfile(state);
  if (!profile) return undefined;
  const intakeByDate = Object.fromEntries(
    Object.entries(entriesByDate(state)).map(([d, list]) => [d, D.dayTotals(list, foods).kcal ?? 0]),
  );
  if (isSwiftState(state)) {
    const r = swiftTargets(state, profile, intakeByDate, ctx.today);
    const e = r.expenditure;
    const adaptive: Json = e.updatedDays > 0
      ? { status: 'ok', tdee: e.tdee, weeklyChangeKg: e.weeklyChangeKg, avgIntake: e.avgIntake, loggedDays: e.loggedDays }
      : { status: 'insufficient', loggedDays: e.loggedDays, weighIns: e.weighIns } as Json;
    const checkIn = r.checkIn ? { date: r.checkIn.date, tdee: r.checkIn.tdee, trend_weight_kg: r.checkIn.trendWeightKg } : undefined;
    return { profile, targets: r.targets, adaptive, explanation: explainSwiftTargets(profile, r), checkIn };
  }
  const adaptive = D.estimateAdaptiveTdee(state.weights ?? [], intakeByDate, ctx.today);
  const targets = D.computeTargets(profile, adaptive.status === 'ok' ? adaptive.tdee : undefined, new Date(`${ctx.today}T12:00:00Z`));
  return { profile, targets, adaptive, explanation: D.explainTargets(profile, targets) as string[], checkIn: undefined };
}

function dayTargetFor(state: AppState, ctx: ToolContext, date: string, t = targetsFor(state, ctx)) {
  if (!t) return undefined;
  const d = D.dayTargets(t.targets, t.profile, trainingDaySet(state).has(date));
  return { kcal: d.kcal, protein: t.targets.protein, carbs: d.carbs, fat: t.targets.fat, training_day: d.isTrainingDay };
}

function requireProfile(state: AppState) {
  if (!state.profile) throw new ToolError('O perfil ainda não foi preenchido no app (Perfil › Meu perfil).');
}

const exerciseMap = (state: AppState): Record<string, Json> => {
  const m: Record<string, Json> = {};
  for (const e of D.EXERCISES) m[e.id] = e;
  for (const e of Object.values(state.customExercises ?? {}) as Json[]) m[e.id] = e;
  return m;
};

function describeWorkout(w: Json, ex: Record<string, Json>, detailed: boolean) {
  const base = {
    id: w.id,
    name: w.name,
    date: String(w.startedAt).slice(0, 10),
    started_at: w.startedAt,
    duration_min: D.workoutDurationMin(w),
    volume_kg: r0(D.workoutVolume(w)),
    working_sets: D.completedSets(w),
    notes: w.notes,
  };
  if (!detailed) return { ...base, exercises: w.exercises.map((e: Json) => ex[e.exerciseId]?.name ?? e.exerciseId) };
  return {
    ...base,
    exercises: w.exercises.map((e: Json, exerciseIndex: number) => ({
      exercise_index: exerciseIndex,
      exercise_id: e.exerciseId,
      name: ex[e.exerciseId]?.name ?? e.exerciseId,
      notes: e.notes,
      sets: e.sets
        .map((s: Json, setIndex: number) => ({ set_index: setIndex, ...setOut(s) }))
        .filter((_: Json, i: number) => e.sets[i].done),
    })),
  };
}

function setOut(s: Json) {
  return { type: s.type, kg: s.weightKg, reps: s.reps, seconds: s.durationSec, km: s.distanceKm, rpe: s.rpe };
}

/** kcal declaradas × 4P + 4C + 9G (fibra fora). Avisa quando a diferença passa de 15%. */
export function macroKcalCheck(per100g: Json) {
  const fromMacros = 4 * (per100g.protein ?? 0) + 4 * (per100g.carbs ?? 0) + 9 * (per100g.fat ?? 0);
  const kcal = per100g.kcal ?? 0;
  const diff = Math.abs(kcal - fromMacros) / Math.max(kcal, fromMacros, 1);
  return {
    kcal,
    kcal_from_macros: r0(fromMacros),
    ...(diff > 0.15 && Math.abs(kcal - fromMacros) > 10
      ? { warning: `As kcal (${r0(kcal)}) não batem com os macros (${r0(fromMacros)} kcal por 4P+4C+9G). Confira o rótulo.` }
      : {}),
  };
}

/** Média dos 7 dias antes de hoje (hoje ainda está em andamento) e a tendência do peso na semana. */
function lastWeek(state: AppState, ctx: ToolContext, foods: Record<string, Json>, t: Json) {
  const byDate = entriesByDate(state);
  const start = addDays(ctx.today, -7);
  const end = addDays(ctx.today, -1);
  const totals: Json[] = [];
  let kcalHit = 0;
  let proteinHit = 0;
  for (let d = start; d <= end; d = addDays(d, 1)) {
    const list = byDate[d];
    if (!list?.length) continue;
    const n = D.dayTotals(list, foods);
    totals.push(n);
    const target = dayTargetFor(state, ctx, d, t);
    if (target && Math.abs((n.kcal ?? 0) - target.kcal) <= target.kcal * 0.1) kcalHit++;
    if (target && (n.protein ?? 0) >= target.protein * 0.95) proteinHit++;
  }
  const avg = (k: string) => (totals.length ? totals.reduce((s, n) => s + (n[k] ?? 0), 0) / totals.length : undefined);
  const nutrition = {
    start_date: start,
    end_date: end,
    logged_days: totals.length,
    average: totals.length ? { kcal: r0(avg('kcal')), protein: r1(avg('protein')), carbs: r1(avg('carbs')), fat: r1(avg('fat')), fiber: r1(avg('fiber')) } : null,
    ...(t ? { kcal_target_hit_days: kcalHit, protein_target_hit_days: proteinHit, note: 'Meta de kcal batida = dentro de 10% da meta do dia; proteína = 95% ou mais.' } : {}),
  };

  const trend = (trendWeights(state.weights ?? []) as Json[]).filter((w) => w.date <= ctx.today);
  const now = trend.at(-1);
  const before = [...trend].reverse().find((w) => now && w.date <= addDays(now.date, -7));
  const weight = now
    ? {
        trend_kg: r1(now.kg),
        as_of: now.date,
        ...(before
          ? { trend_kg_week_before: r1(before.kg), change_kg_per_week: Math.round(((now.kg - before.kg) / daysBetween(before.date, now.date)) * 7 * 100) / 100 }
          : { note: 'Ainda não há pesagem de uma semana antes para comparar.' }),
      }
    : null;
  return { nutrition, weight };
}

/**
 * Peso de tendência igual ao do app de iPhone (WeightMath.trend): média móvel exponencial no tempo
 * (alpha vale por dia, não por pesagem), que recomeça depois de 21 dias sem pesar e usa média simples
 * nas primeiras pesagens de cada trecho. Assim a curva passa pelo meio da nuvem de pontos.
 */
export function trendWeights(entries: Json[], alpha = 0.1, resetAfterDays = 21): { date: string; kg: number }[] {
  const out: { date: string; kg: number }[] = [];
  let t: number | undefined;
  let lastDay: number | undefined;
  let n = 0;
  for (const e of [...entries].sort((a, b) => a.date.localeCompare(b.date))) {
    const day = Date.parse(`${e.date}T00:00:00Z`) / 86400000;
    const gap = lastDay === undefined ? Infinity : day - lastDay;
    if (t === undefined || gap > resetAfterDays) {
      t = e.kg;
      n = 1;
    } else {
      n++;
      const perDay = 1 - Math.pow(1 - alpha, Math.max(1, gap));
      t = t + Math.max(perDay, 1 / n) * (e.kg - t);
    }
    lastDay = day;
    out.push({ date: e.date, kg: t! });
  }
  return out;
}

function localDay(timeZone: string, at: Date): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(at);
}

/** Meta de água do iPhone (WaterGoal.swift): 35 ml/kg, mínimo 2,0 L (homem) ou 1,6 L (mulher), +500 ml em dia de treino. */
export function waterGoalMl(weightKg: number, sex: string, trainingDay: boolean): number {
  const base = Math.max(35 * weightKg, sex === 'male' ? 2000 : 1600);
  return Math.round((base + (trainingDay ? 500 : 0)) / 100) * 100;
}

/** Dia de treino para a água: marcado em trainingDays ou com treino concluído no dia (no fuso do usuário). */
function isWaterTrainingDay(state: AppState, ctx: ToolContext, date: string): boolean {
  if (trainingDaySet(state).has(date)) return true;
  const tz = ctx.timeZone ?? 'America/Sao_Paulo';
  return ((state.workouts ?? []) as Json[]).some((w) => w.endedAt && localDay(tz, new Date(w.startedAt)) === date);
}

// ----- água das bebidas do diário (cópia de BeverageWater.swift: mude os dois juntos) -----
// A EFSA (2010) conta "bebidas de todo tipo" na ingestão de água; café e chá hidratam como a água
// (Maughan et al. 2016, Beverage Hydration Index; Killer et al. 2014). Álcool fica de fora.
// Teor de água (g/100 g): USDA FoodData Central (SR Legacy) e TACO (umidade). 1 g de bebida ≈ 1 ml.
const BEVERAGE_EXCLUDED = new Set([
  'po', 'solido', 'condensado', 'creme', 'doce', 'pudim', 'bolo', 'torta', 'mousse', 'sorvete', 'biscoito',
  'pao', 'arroz', 'tablete', 'cubo', 'granulado', 'barra', 'capsula', 'grao', 'graos', 'folha', 'folhas',
  'cerveja', 'chope', 'vinho', 'vodka', 'whisky', 'uisque', 'cachaca', 'aguardente', 'gin', 'rum', 'licor',
  'caipirinha', 'drink', 'espumante', 'sake', 'tequila', 'chocolate', 'bolacha', 'bicarbonato', 'erva', 'conserva',
]);

export function beverageKind(name: string): { label: string; waterPer100g: number } | undefined {
  const t = name.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  const has = new Set(t);
  if (t.some((w) => BEVERAGE_EXCLUDED.has(w))) return undefined;
  const any = (...w: string[]) => w.some((x) => has.has(x));
  const phrase = ` ${t.join(' ')} `;
  const contains = (p: string) => phrase.includes(` ${p} `);
  const k = (label: string, waterPer100g: number) => ({ label, waterPer100g });
  const sugarFree = any('zero', 'diet') || contains('sem acucar');
  if (any('refrigerante', 'refri', 'pepsi', 'fanta', 'sprite', 'soda', 'schweppes', 'tonica', 'kuat', 'sukita', 'dolly')
    || contains('coca cola') || has.has('coca') || (has.has('guarana') && !has.has('natural'))) {
    if (any('tonica')) return k('Água tônica', 91);
    return sugarFree ? k('Refrigerante zero', 99) : k('Refrigerante', 89);
  }
  if (any('isotonico', 'isotonica', 'gatorade', 'powerade')) return k('Isotônico', 94);
  if (any('energetico', 'monster') || contains('red bull')) return k('Energético', 89);
  if (any('kombucha')) return k('Kombucha', 96);
  if (has.has('coco') && has.has('agua')) return k('Água de coco', 95);
  if (any('cafe', 'espresso', 'expresso', 'cappuccino', 'capuccino', 'latte', 'coado')) {
    if (any('leite', 'cappuccino', 'capuccino', 'latte')) return k('Café com leite', 90);
    if (any('espresso', 'expresso')) return k('Café espresso', 98);
    return k('Café', 99);
  }
  if (any('cha', 'mate', 'chimarrao', 'terere', 'infusao')) return k('Chá', 99.7);
  if (any('suco', 'nectar', 'limonada', 'refresco') || contains('caldo de cana') || contains('cana caldo de')) return k('Suco', 88);
  if (any('kefir', 'achocolatado', 'toddynho') || contains('bebida lactea') || contains('leite fermentado')
    || contains('iogurte liquido') || contains('iogurte para beber')) return k('Bebida láctea', 83);
  const first = t[0] ?? '';
  if ((first === 'leite' || contains('leite de vaca') || contains('leite integral') || contains('leite desnatado')
    || contains('leite semidesnatado')) && !has.has('coco')) {
    if (any('amendoa', 'aveia', 'soja', 'arroz', 'castanha', 'vegetal')) return k('Leite vegetal', 92);
    if (any('desnatado', 'semidesnatado')) return k('Leite', 90);
    return k('Leite', 88);
  }
  if (contains('bebida vegetal')) return k('Leite vegetal', 92);
  if (first === 'agua') return k('Água', 100);
  return undefined;
}

/** Bebidas de um dia do diário que contam como água. */
function drinksOn(state: AppState, date: string, foods = allFoods(state)) {
  const out: { food: string; kind: string; grams: number; water_ml: number }[] = [];
  for (const e of (state.entries ?? []) as Json[]) {
    if (e.date !== date) continue;
    const f = foods[e.foodId];
    const k = f ? beverageKind(String(f.name ?? '')) : undefined;
    if (k && e.grams > 0) out.push({ food: f.name, kind: k.label, grams: e.grams, water_ml: Math.round((e.grams * k.waterPer100g) / 100) });
  }
  return out;
}

function waterDay(state: AppState, ctx: ToolContext, date: string, foods = allFoods(state)) {
  const p = state.profile;
  const training = isWaterTrainingDay(state, ctx, date);
  const goal = p ? waterGoalMl(p.weightKg, p.sex, training) : undefined;
  const logged = state.waterLog?.[date] ?? 0;
  const drinks = drinksOn(state, date, foods);
  const fromDrinks = drinks.reduce((s, d) => s + d.water_ml, 0);
  const ml = logged + fromDrinks;
  return {
    date, ml, logged_ml: logged, drinks_ml: fromDrinks, drinks: drinks.length ? drinks : undefined,
    goal_ml: goal, pct: goal ? r0((ml / goal) * 100) : undefined, training_day: training,
  };
}

/** O app de iPhone (Swift) não tem settings nem recipes e guarda os pratos como objeto por id. */
export function isSwiftState(state: AppState): boolean {
  if (Array.isArray(state.trainingDays)) return true;
  if (state.savedMeals && !Array.isArray(state.savedMeals)) return true;
  if ('settings' in state || 'recipes' in state) return false;
  return 'bodyFatLog' in state || 'stepsLog' in state || 'goalHistory' in state || 'expenditureDynamic' in state;
}

function savedMealList(state: AppState): Json[] {
  const m = state.savedMeals;
  return Array.isArray(m) ? m : Object.values(m ?? {});
}

function savedMealOut(m: Json, foods: Record<string, Json>) {
  const items = (m.items as Json[]).map((i) => {
    const f = foods[i.foodId];
    return { food_id: i.foodId, food: f ? f.name : 'alimento removido', grams: i.grams, ...macros(f ? D.scaleNutrients(f.per100g, i.grams) : {}) };
  });
  const totals = D.sumNutrients((m.items as Json[]).map((i) => (foods[i.foodId] ? D.scaleNutrients(foods[i.foodId].per100g, i.grams) : {})));
  const b = batchInfo(m);
  const batch = b
    ? {
        raw_weight_g: r1(b.raw),
        cooked_weight_g: b.cooked,
        servings: b.servings,
        serving_cooked_g: r1(b.servingWeight),
        per100g_cooked: macros(D.scaleNutrients(totals, (100 / b.final) * 100)),
        per_serving: macros(D.scaleNutrients(totals, 100 / b.servings)),
        ...(b.cooked ? {} : { warning: 'Sem o peso pronto: o app usa a soma crua. Informe cooked_weight_g quando pesar o lote pronto.' }),
      }
    : undefined;
  return { id: m.id, name: m.name, meal: m.meal, items, totals: macros(totals), ...(batch ? { batch } : {}), last_used_at: m.lastUsedAt };
}

function recipeOut(r: Json, foods: Record<string, Json>) {
  const food = D.recipeToFood(r, foods);
  return {
    id: r.id,
    food_id: food.id,
    name: r.name,
    portions: r.portions,
    servings: r.portions,
    cooked_weight_grams: r.cookedWeightGrams,
    cooked_weight_g: r.cookedWeightGrams,
    raw_weight_g: r1(D.recipeRawWeight(r)),
    ...(r.cookedWeightGrams ? {} : { warning: 'Sem o peso final pronto: o app usa a soma crua dos ingredientes. Informe cooked_weight_g quando pesar.' }),
    ingredients: (r.ingredients as Json[]).map((i) => ({ food_id: i.foodId, food: foods[i.foodId]?.name ?? 'alimento removido', grams: i.grams })),
    per100g: macros(food.per100g),
    per_portion: { grams: food.servingGrams, ...macros(D.scaleNutrients(food.per100g, food.servingGrams ?? 100)) },
  };
}

const PREP_KEYS = ['raw', 'boiled', 'roasted', 'grilled'];
const PREP_DESCRIPTION = 'Preparo em que o alimento foi pesado: raw = cru, boiled = cozido em água, roasted = airfryer/assado, grilled = grelhado/refogado. O app converte para o peso de referência do alimento (o estado em que ele foi cadastrado), com o fator medido pelo usuário (set_cooking_factor) ou o padrão.';

/** Fatores medidos de um alimento (pronto ÷ cru), por preparo. */
function measuredFactors(state: AppState, foodId: string): Json {
  const own = state.cookingFactors?.[foodId];
  return own && typeof own === 'object' ? own : {};
}

function preparationsOut(state: AppState, food: Json) {
  return (D.preparationsFor(food, measuredFactors(state, food.id)) as Json[]).map((p) => ({
    preparation: p.prep,
    label: p.label,
    factor: Math.round(p.factor * 1000) / 1000,
    measured: p.measured,
    registered_as: p.base || undefined,
    reference_grams_per_100g: Math.round(p.gramsPerGram * 1000) / 10,
  }));
}

/** Gramas pesados num preparo → gramas de referência do alimento. */
function gramsFromPreparation(state: AppState, food: Json, prep: string, grams: number): number {
  if (!PREP_KEYS.includes(prep)) throw new ToolError('preparation deve ser raw, boiled, roasted ou grilled.');
  if (food.kind === 'recipe' || food.source === 'recipe') throw new ToolError(`${food.name} é receita: informe os gramas prontos sem preparation.`);
  const k = D.gramsPerPreparedGram(food, prep, measuredFactors(state, food.id));
  if (!k) {
    throw new ToolError(`${food.name} não tem fator para ${D.PREP_LABEL[prep]}. Meça o rendimento (set_cooking_factor) ou registre os gramas como cadastrado.`);
  }
  return Math.round(grams * k * 10) / 10;
}

/** Prato em lote (iPhone): tem peso pronto ou foi dividido em porções. */
function batchInfo(m: Json) {
  const raw = ((m.items ?? []) as Json[]).reduce((s, i) => s + (Number(i.grams) || 0), 0);
  const cooked = Number(m.cookedWeight) > 0 ? Number(m.cookedWeight) : undefined;
  const servings = Number(m.servings) > 1 ? Math.round(Number(m.servings)) : undefined;
  if (!cooked && !servings) return undefined;
  const final = cooked ?? raw;
  return { raw, cooked, servings: servings ?? 1, final, servingWeight: final / (servings ?? 1) };
}

/** Micronutrientes de um total (só os que existem), na unidade do app. */
function microsOut(n: Json) {
  const out: Json = {};
  for (const info of D.NUTRIENTS as Json[]) {
    if (['kcal', 'protein', 'carbs', 'fat', 'fiber'].includes(info.key)) continue;
    const v = n?.[info.key];
    if (typeof v === 'number' && v > 0) out[info.key] = `${r1(v)} ${info.unit}`;
  }
  return Object.keys(out).length ? out : undefined;
}

/** Sódio do dia como o app mostra: total, sal equivalente, limite (teto), fontes e alimentos sem o dado. */
function sodiumOut(state: AppState, list: Json[], foods: Json, top = 5) {
  const d = D.sodiumDay(list, foods, D.sodiumLimit(state.sodiumLimitMg));
  return {
    mg: r0(d.mg),
    salt_g: r1(d.saltG),
    limit_mg: d.limitMg,
    pct_of_limit: r0(d.ratio * 100),
    status: d.status === 'over' ? 'acima do limite' : d.status === 'near' ? 'perto do limite' : 'dentro do limite',
    left_mg: r0(d.leftMg),
    top_sources: d.sources.slice(0, top).map((x: Json) => ({ food_id: x.foodId, food: x.name, mg: r0(x.mg), pct: r0(x.pct * 100) })),
    ...(d.missing.length
      ? { foods_without_sodium: d.missing.map((m: Json) => ({ food_id: m.foodId, food: m.name, grams: r0(m.grams) })), note: 'Esses alimentos não informam sódio: o total pode estar abaixo do real. Complete com update_food (per100g.sodium em mg).' }
      : {}),
  };
}

function foodInUse(state: AppState, foodId: string): boolean {
  return (
    ((state.entries ?? []) as Json[]).some((e) => e.foodId === foodId) ||
    savedMealList(state).some((m) => (m.items as Json[]).some((i) => i.foodId === foodId)) ||
    (Object.values(state.recipes ?? {}) as Json[]).some((r) => (r.ingredients as Json[]).some((i) => i.foodId === foodId))
  );
}

const NUTRIENT_KEYS = new Set<string>((D.NUTRIENTS as Json[]).map((n) => n.key));
const NUTRIENT_ALIASES: Record<string, string> = { sugar: 'sugars' };

/**
 * Só chaves que os dois apps conhecem (D.NUTRIENTS), com apelidos trocados pelo nome certo.
 * Uma chave estranha (ex.: "sugar") fazia o iPhone recusar o alimento e, com ele, todo o customFoods.
 */
export function cleanNutrients(p: Json): Record<string, number> {
  const out: Record<string, number> = {};
  for (const [k, v] of Object.entries(p ?? {})) {
    const key = NUTRIENT_ALIASES[k] ?? k;
    if (!NUTRIENT_KEYS.has(key) || typeof v !== 'number' || !Number.isFinite(v)) continue;
    if (key !== k && key in (p ?? {})) continue; // o nome certo já veio junto
    out[key] = Math.round(v * 1000) / 1000;
  }
  return out;
}

const LEGACY_SWIFT_KEYS = new Set<string>(D.LEGACY_SWIFT_NUTRIENT_KEYS as string[]);

/**
 * iPhone com app anterior aos micronutrientes novos (fósforo, B1…, ômega-3) recusa o alimento inteiro
 * quando vê uma chave que não conhece. O app novo marca o envio com nutrientFormat 2.
 */
export function nutrientKeysFor(state: AppState): Set<string> {
  return isSwiftState(state) && Number(state.nutrientFormat ?? 0) < 2 ? LEGACY_SWIFT_KEYS : NUTRIENT_KEYS;
}

function onlyKeys(p: Json, keys: Set<string>): Json {
  const out: Json = {};
  for (const [k, v] of Object.entries(p ?? {})) if (keys.has(k)) out[k] = v;
  return out;
}

/** Conserta o que versões antigas do conector gravaram fora do formato (roda antes de toda gravação). */
export function repairState(state: AppState): void {
  const keys = nutrientKeysFor(state);
  if (state.customFoods && typeof state.customFoods === 'object') {
    for (const [id, f] of Object.entries(state.customFoods as Record<string, Json>)) {
      if (f?.per100g && Object.keys(f.per100g).some((k) => !keys.has(k))) state.customFoods[id] = { ...f, per100g: onlyKeys(cleanNutrients(f.per100g), keys) };
    }
  }
  for (const [id, sup] of Object.entries((state.supplements ?? {}) as Record<string, Json>)) {
    if (sup?.nutrients && Object.keys(sup.nutrients).some((k) => !keys.has(k))) state.supplements[id] = { ...sup, nutrients: onlyKeys(cleanNutrients(sup.nutrients), keys) };
  }
}

const PER100G = {
  type: 'object',
  properties: {
    kcal: { type: 'number', minimum: 0, maximum: 950 },
    protein: { type: 'number', minimum: 0, maximum: 100 },
    carbs: { type: 'number', minimum: 0, maximum: 100 },
    fat: { type: 'number', minimum: 0, maximum: 100 },
    fiber: { type: 'number', minimum: 0, maximum: 100 },
    sugars: { type: 'number', minimum: 0, maximum: 100, description: 'Açúcares totais (g por 100 g)' },
    sugar: { type: 'number', minimum: 0, maximum: 100, description: 'Apelido de sugars (gravado como sugars)' },
    addedSugars: {
      type: 'number',
      minimum: 0,
      maximum: 100,
      description: 'Açúcares adicionados (g por 100 g), a linha "Açúcares adicionados" do rótulo brasileiro. Conta no limite diário de açúcar do app.',
    },
    transFat: { type: 'number', minimum: 0, maximum: 100, description: 'Gorduras trans (g por 100 g)' },
    saturatedFat: { type: 'number', minimum: 0, maximum: 100, description: 'Gorduras saturadas (g por 100 g)' },
    sodium: { type: 'number', minimum: 0, maximum: 40000, description: 'mg por 100 g' },
    // Demais vitaminas, minerais e ômegas, na unidade do app (mg, µg ou g por 100 g).
    ...Object.fromEntries(
      (D.NUTRIENTS as Json[])
        .filter((n) => !['kcal', 'protein', 'carbs', 'fat', 'fiber', 'sugars', 'addedSugars', 'transFat', 'saturatedFat', 'sodium'].includes(n.key))
        .map((n) => [n.key, { type: 'number', minimum: 0, description: `${n.label} (${n.unit} por 100 g)` }]),
    ),
  },
  additionalProperties: false,
};

const MEASUREMENT_SITES = ['neck', 'shoulders', 'chest', 'waist', 'hips', 'leftBicep', 'rightBicep', 'leftForearm', 'rightForearm', 'leftThigh', 'rightThigh', 'leftCalf', 'rightCalf'];
/** Nomes das medidas no app Expo (sem lado = esquerdo). */
const EXPO_SITE: Record<string, string> = {
  neck: 'neckCm', shoulders: 'shouldersCm', chest: 'chestCm', waist: 'waistCm', hips: 'hipCm',
  leftBicep: 'armCm', rightBicep: 'armRightCm', leftForearm: 'forearmCm', leftThigh: 'thighCm', rightThigh: 'thighRightCm', leftCalf: 'calfCm',
};

function trendKg(state: AppState): number | undefined {
  const t = (trendWeights(state.weights ?? []) as Json[]).at(-1)?.kg;
  return t === undefined ? undefined : Math.round(t * 10) / 10;
}

/** Como o app: o peso do perfil segue o peso de tendência, que ignora oscilações de água e sal. */
function applyTrendToProfile(state: AppState) {
  const t = trendKg(state);
  if (state.profile && t !== undefined && state.autoWeightFromLog !== false && Math.abs(state.profile.weightKg - t) >= 0.05) {
    state.profile = { ...state.profile, weightKg: t };
  }
}

/** iPhone: mudar objetivo, peso alvo ou ritmo abre um novo período no histórico de metas (como saveProfile no app). */
function recordGoalPeriod(state: AppState, old: Json, ctx: ToolContext) {
  const p = state.profile;
  if (!isSwiftState(state) || !old || !p) return;
  if (old.goal === p.goal && old.goalWeightKg === p.goalWeightKg && old.weeklyRatePct === p.weeklyRatePct) return;
  const history = ((state.goalHistory ?? []) as Json[]).filter((g) => g.start !== ctx.today);
  const last = history.at(-1);
  const fallback = { bulk: 0.25, cut: 0.5, recomp: 0 }[p.goal as string] ?? 0;
  const magnitude = p.goal === 'recomp' ? 0 : (p.weeklyRatePct ?? (last && last.goal === p.goal ? Math.abs(last.weeklyRatePct) : fallback));
  history.push({
    start: ctx.today,
    goal: p.goal,
    startWeightKg: trendKg(state) ?? p.weightKg,
    ...(p.goalWeightKg ? { goalWeightKg: p.goalWeightKg } : {}),
    weeklyRatePct: p.goal === 'cut' ? -magnitude : magnitude,
  });
  state.goalHistory = history;
}

function routineOut(r: Json, ex: Record<string, Json>) {
  return {
    id: r.id,
    name: r.name,
    folder: r.folder,
    exercises: r.exercises.map((e: Json) => ({
      exercise_id: e.exerciseId,
      name: ex[e.exerciseId]?.name ?? e.exerciseId,
      sets: e.sets,
      rep_min: e.repRange?.[0],
      rep_max: e.repRange?.[1],
      rest_sec: e.restSec,
      superset_id: e.supersetId,
    })),
  };
}

function uid(ctx: ToolContext) {
  return ctx.newId();
}

// ---------- ferramentas ----------

// ---------- lista de compras ----------

const SHOP_CATS: string[] = D.SHOPPING_CATEGORIES.map((c: Json) => c.key);
const SHOP_CAT_LABEL: Record<string, string> = Object.fromEntries(D.SHOPPING_CATEGORIES.map((c: Json) => [c.key, `${c.emoji} ${c.label}`]));
const SHOP_UNITS: string[] = D.SHOPPING_UNITS;

/** Pratos como o domínio espera (lista com id e itens), nos dois formatos de app. */
function shoppingMeals(state: AppState): Json[] {
  return savedMealList(state).map((m) => ({ id: m.id, name: m.name, items: m.items ?? [] }));
}

function shoppingItemOut(it: Json, history: Json[]) {
  const up = D.unitPrice(it);
  const change = D.priceChange(history, it);
  return {
    item_id: it.id,
    name: it.name,
    amount: it.amount,
    unit: it.unit,
    section: it.category,
    checked: Boolean(it.checked),
    ...(it.cookedGrams ? { cooked_grams_in_plan: it.cookedGrams } : {}),
    ...(it.manual ? { manual: true } : {}),
    ...(it.priceBrl !== undefined ? { price_brl: it.priceBrl } : {}),
    ...(up ? { unit_price_brl: up.value, unit_price_per: up.per } : {}),
    ...(change ? { previous_unit_price_brl: change.previous, price_change_pct: change.changePct } : {}),
  };
}

function shoppingListOut(state: AppState) {
  const list = state.shoppingList;
  const history: Json[] = state.shoppingHistory ?? [];
  if (!list) return { list: null, note: 'Ainda não há lista. Use generate_shopping_list com os pratos da semana ou update_shopping_list para adicionar itens.' };
  const meals = new Map(shoppingMeals(state).map((m) => [m.id, m.name]));
  const items = Object.values(list.items ?? {}) as Json[];
  return {
    week_start: list.startDate,
    plan: (list.plan ?? []).map((p: Json) => ({ meal_id: p.mealId, meal: meals.get(p.mealId) ?? 'prato removido', times: p.times })),
    progress: { checked: items.filter((i) => i.checked).length, total: items.length },
    total_paid_brl: D.listTotal(items),
    sections: D.groupedItems(list).map((g: Json) => ({ section: g.category.key, label: SHOP_CAT_LABEL[g.category.key], items: g.items.map((i: Json) => shoppingItemOut(i, history)) })),
  };
}

function parsePrice(v: unknown): number | undefined {
  if (v === null || v === undefined) return undefined;
  const n = Number(v);
  if (!(n >= 0 && n <= 100000)) throw new ToolError('Preço deve estar entre 0 e 100000 reais.');
  return n > 0 ? Math.round(n * 100) / 100 : undefined;
}

const SHOP_ITEM_FIELDS = {
  name: { type: 'string', minLength: 1, maxLength: 80 },
  amount: { type: 'number', exclusiveMinimum: 0, maximum: 100000 },
  unit: { type: 'string', enum: ['g', 'kg', 'un', 'ml', 'L'] },
  section: { type: 'string', enum: ['protein', 'dairy', 'grains', 'veg', 'fruit', 'pantry', 'other'], description: 'Seção do mercado' },
  price_brl: { type: ['number', 'null'], minimum: 0, description: 'Preço pago pelo item inteiro nesta semana, em reais (null apaga)' },
};


// ---------- whey de reserva (fim do dia) ----------

/** Minutos do dia agora, no fuso do usuário. */
function localMinutes(ctx: ToolContext): number {
  const tz = ctx.timeZone ?? 'America/Sao_Paulo';
  const parts = new Intl.DateTimeFormat('en-GB', { timeZone: tz, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).formatToParts(new Date(ctx.nowIso));
  const get = (t: string) => Number(parts.find((p) => p.type === t)?.value ?? 0);
  return get('hour') * 60 + get('minute');
}

function wheyOut(f: Json) {
  return f ? { food_id: f.id, name: f.name, brand: f.brand, protein_per_100g: r1(f.per100g?.protein), kcal_per_100g: r0(f.per100g?.kcal) } : null;
}

/** Proteína que falta no dia e a dose de whey sugerida (a mesma conta do Diário). */
function proteinGap(state: AppState, ctx: ToolContext, date: string) {
  const foods = allFoods(state);
  const target = dayTargetFor(state, ctx, date);
  if (!target) throw new ToolError('O perfil ainda não foi preenchido no app (Perfil › Meu perfil).');
  const list = entriesByDate(state)[date] ?? [];
  const eaten = D.dayTotals(list, foods);
  const cfg = D.topUpSettings(state.proteinTopUp);
  const whey = D.pickWhey(state.proteinTopUp, foods, new Set(Object.keys(state.customFoods ?? {})));
  const r = D.proteinTopUp({ eatenProtein: eaten.protein ?? 0, eatenKcal: eaten.kcal ?? 0, targetProtein: target.protein, targetKcal: target.kcal, whey, minGapG: cfg.minGapG });
  return { r, whey, cfg, eaten, target, list };
}

const TOP_UP_STATUS: Record<string, string> = {
  met: 'Meta de proteína batida: nada a repor.',
  small: 'Falta pouco (até o limite configurado): o app não sugere whey.',
  no_whey: 'Nenhum whey cadastrado: cadastre o do usuário (create_food ou lookup_barcode) e escolha em update_settings.protein_top_up.food_id.',
  suggest: 'Dose sugerida para fechar a proteína do dia (registre com log_protein_top_up depois de confirmar).',
  far_below: 'O dia ficou muito abaixo da meta: mesmo a dose máxima (~40 g de proteína) não fecha. Sugira uma refeição de comida, não mais whey.',
};

const TOOLS: ToolDef[] = [
  {
    name: 'get_overview',
    title: 'Resumo de hoje',
    description:
      'Visão geral do usuário no HeavyFactor: perfil, objetivo, metas diárias (kcal, proteína, carboidrato, gordura), gasto energético (adaptativo quando há dados), o que já comeu hoje, média dos últimos 7 dias (sem contar hoje) com quantos dias bateu as metas, peso de tendência e a variação na semana, último peso e último treino. Use primeiro para entender o contexto.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: true,
    run: (state, _args, ctx) => {
      const foods = allFoods(state);
      const t = targetsFor(state, ctx, foods);
      const today = (entriesByDate(state)[ctx.today] ?? []) as Json[];
      const weights = [...(state.weights ?? [])].sort((a: Json, b: Json) => a.date.localeCompare(b.date));
      const workouts = [...(state.workouts ?? [])].sort((a: Json, b: Json) => String(b.startedAt).localeCompare(String(a.startedAt)));
      const ex = exerciseMap(state);
      const week = lastWeek(state, ctx, foods, t);
      return {
        today: ctx.today,
        profile: t?.profile ?? null,
        goal: t ? D.GOALS[t.profile.goal]?.label : undefined,
        targets: t ? { ...t.targets, today: dayTargetFor(state, ctx, ctx.today, t), explanation: t.explanation, ...(t.checkIn ? { from_check_in: t.checkIn } : {}) } : null,
        energy_expenditure:
          t?.adaptive.status === 'ok'
            ? { source: 'adaptativo', tdee: r0(t.adaptive.tdee), weekly_change_kg: r1(t.adaptive.weeklyChangeKg), logged_days: t.adaptive.loggedDays }
            : { source: 'fórmula', note: 'Ainda faltam dias registrados ou pesagens para o gasto adaptativo.' },
        eaten_today: macros(D.dayTotals(today, foods)),
        eaten_today_micronutrients: microsOut(D.dayTotals(today, foods)),
        sodium_today: sodiumOut(state, today, foods, 3),
        entries_today: today.length,
        steps_today: state.stepsLog?.[ctx.today],
        water_today: isSwiftState(state) ? waterDay(state, ctx, ctx.today) : undefined,
        last_7_days: week.nutrition,
        weight_trend: week.weight,
        last_weight: weights.at(-1) ?? null,
        last_workout: workouts[0] ? describeWorkout(workouts[0], ex, false) : null,
        counts: {
          diary_entries: (state.entries ?? []).length,
          weigh_ins: weights.length,
          workouts: workouts.length,
          routines: Object.keys(state.routines ?? {}).length,
          saved_meals: savedMealList(state).length,
          recipes: Object.values(state.recipes ?? {}).filter((r: Json) => !r.archived).length,
        },
      };
    },
  },
  {
    name: 'get_diary',
    title: 'Diário alimentar',
    description:
      'Refeições registradas por dia e por refeição, com cada alimento (id do lançamento, gramas, kcal e macros), totais do dia e meta do dia. Padrão: hoje. Até 92 dias por chamada; para períodos longos prefira get_nutrition_summary.',
    inputSchema: {
      type: 'object',
      properties: { start_date: DATE, end_date: DATE },
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args, ctx) => {
      const [start, end] = range(args, ctx, 1);
      const foods = allFoods(state);
      const byDate = entriesByDate(state);
      const t = targetsFor(state, ctx, foods);
      const days = [];
      for (let d = start; d <= end; d = addDays(d, 1)) {
        const list = byDate[d] ?? [];
        const meals: Record<string, Json[]> = {};
        for (const e of list) {
          const f = foods[e.foodId];
          (meals[MEAL_LABEL[e.meal] ?? e.meal] ??= []).push({
            entry_id: e.id,
            food_id: e.foodId,
            food: f ? `${f.name}${f.brand ? ` (${f.brand})` : ''}` : 'alimento removido',
            grams: e.grams,
            note: e.note,
            ...macros(f ? D.scaleNutrients(f.per100g, e.grams) : {}),
          });
        }
        const total = D.dayTotals(list, foods);
        days.push({ date: d, meals, totals: macros(total), micronutrients: microsOut(total), sodium: sodiumOut(state, list, foods, 3), target: dayTargetFor(state, ctx, d, t) });
      }
      return { days };
    },
  },
  {
    name: 'get_nutrition_summary',
    title: 'Resumo da alimentação',
    description:
      'Totais diários e médias de calorias, macros, fibra e micronutrientes num período (padrão: últimos 14 dias), comparados com as metas e com os valores diários de referência da ANVISA. Mostra em quantos dias a meta de proteína foi atingida. Dias sem registro ficam fora das médias.',
    inputSchema: {
      type: 'object',
      properties: { start_date: DATE, end_date: DATE },
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args, ctx) => {
      const [start, end] = range(args, ctx, 14);
      const foods = allFoods(state);
      const byDate = entriesByDate(state);
      const t = targetsFor(state, ctx, foods);
      const days: Json[] = [];
      const totals: Json[] = [];
      let proteinHit = 0;
      for (let d = start; d <= end; d = addDays(d, 1)) {
        const list = byDate[d];
        if (!list?.length) continue;
        const n = D.dayTotals(list, foods);
        totals.push(n);
        const target = dayTargetFor(state, ctx, d, t);
        if (target && (n.protein ?? 0) >= target.protein * 0.95) proteinHit++;
        days.push({ date: d, ...macros(n), target_kcal: target?.kcal, target_protein: target?.protein });
      }
      const sum = D.sumNutrients(totals);
      const avg: Json = {};
      for (const info of D.NUTRIENTS) {
        const v = sum[info.key];
        if (v !== undefined && totals.length) avg[info.key] = { value: r1(v / totals.length), unit: info.unit, label: info.label };
      }
      const reference: Json = {};
      for (const [k, v] of Object.entries(D.DAILY_REFERENCE)) {
        if (avg[k]) reference[k] = { average: avg[k].value, reference: v, pct: r0((avg[k].value / (v as number)) * 100) };
      }
      return {
        start_date: start,
        end_date: end,
        logged_days: totals.length,
        protein_target_hit_days: t ? proteinHit : undefined,
        targets: t?.targets,
        daily_averages: avg,
        micronutrients_vs_reference: reference,
        sodium_limit_mg: D.sodiumLimit(state.sodiumLimitMg),
        note: 'Sódio é limite máximo, não meta (limite escolhido em sodium_limit_mg; detalhes por dia em get_sodium). Micronutrientes só contam alimentos que têm esse dado (TACO e rótulos completos).',
        days,
      };
    },
  },
  {
    name: 'get_sodium',
    title: 'Sódio',
    description:
      'Sódio por dia, como na tela Sódio do app: total em mg, equivalente em sal (1 g de sódio = 2,5 g de sal), limite diário (teto, não meta; padrão 2.000 mg da OMS/ANVISA, muda com update_settings.sodium_limit_mg), quanto ainda cabe, os alimentos que mais trouxeram sódio e os que não informam sódio (o total fica abaixo do real). Padrão: hoje; até 92 dias, com a média dos dias registrados.',
    inputSchema: {
      type: 'object',
      properties: { start_date: DATE, end_date: DATE },
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args, ctx) => {
      const [start, end] = range(args, ctx, 1);
      const foods = allFoods(state);
      const byDate = entriesByDate(state);
      const days: Json[] = [];
      for (let d = start; d <= end; d = addDays(d, 1)) {
        const list = byDate[d] ?? [];
        if (!list.length && start !== end) continue;
        days.push({ date: d, ...sodiumOut(state, list, foods) });
      }
      const limit = D.sodiumLimit(state.sodiumLimitMg);
      const logged = days.filter((x) => x.mg > 0 || x.foods_without_sodium);
      const avg = logged.length ? logged.reduce((a, x) => a + x.mg, 0) / logged.length : 0;
      return {
        limit_mg: limit,
        ...(start !== end
          ? { average_mg: r0(avg), average_salt_g: r1(D.saltGrams(avg)), days_over_limit: days.filter((x) => x.mg > limit).length, logged_days: logged.length }
          : {}),
        days,
      };
    },
  },
  {
    name: 'get_weight_history',
    title: 'Pesagens',
    description: 'Pesagens no período (padrão: últimos 90 dias), com o peso de tendência (média móvel exponencial no tempo, como no app: recomeça depois de 21 dias sem pesar) e a variação semanal.',
    inputSchema: { type: 'object', properties: { start_date: DATE, end_date: DATE }, additionalProperties: false },
    readOnly: true,
    run: (state, args, ctx) => {
      const end = args.end_date ?? ctx.today;
      const start = args.start_date ?? addDays(end, -89);
      if (!isDate(start) || !isDate(end) || start > end) throw new ToolError('Datas inválidas (AAAA-MM-DD).');
      const all = [...(state.weights ?? [])].sort((a: Json, b: Json) => a.date.localeCompare(b.date));
      const trend = new Map((trendWeights(all) as Json[]).map((w) => [w.date, w.kg]));
      const list = all.filter((w: Json) => w.date >= start && w.date <= end).map((w: Json) => ({ date: w.date, kg: w.kg, trend_kg: r1(trend.get(w.date)) }));
      let weekly: number | undefined;
      if (list.length >= 2) {
        const a = list[0];
        const b = list[list.length - 1];
        const days = daysBetween(a.date, b.date);
        if (days >= 7) weekly = Math.round((((b.trend_kg ?? b.kg) - (a.trend_kg ?? a.kg)) / days) * 7 * 100) / 100;
      }
      return { start_date: start, end_date: end, weigh_ins: list, weekly_change_kg: weekly };
    },
  },
  {
    name: 'get_workouts',
    title: 'Treinos',
    description:
      'Treinos concluídos no período (padrão: últimos 30 dias), do mais recente ao mais antigo, com exercícios, séries (kg, repetições, RPE), volume e duração. detailed=false devolve só o resumo de cada treino. Inclui séries por grupo muscular no período (faixa recomendada para hipertrofia: 10–20 por semana).',
    inputSchema: {
      type: 'object',
      properties: { start_date: DATE, end_date: DATE, detailed: { type: 'boolean', default: true }, limit: { type: 'integer', minimum: 1, maximum: 100, default: 30 } },
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args, ctx) => {
      const end = args.end_date ?? ctx.today;
      const start = args.start_date ?? addDays(end, -29);
      if (!isDate(start) || !isDate(end) || start > end) throw new ToolError('Datas inválidas (AAAA-MM-DD).');
      const ex = exerciseMap(state);
      const list = ((state.workouts ?? []) as Json[])
        .filter((w) => w.endedAt && String(w.startedAt).slice(0, 10) >= start && String(w.startedAt).slice(0, 10) <= end)
        .sort((a, b) => String(b.startedAt).localeCompare(String(a.startedAt)));
      const sets = D.setsPerMuscle(list, ex, start, end);
      return {
        start_date: start,
        end_date: end,
        total: list.length,
        sets_per_muscle: sets,
        workouts: list.slice(0, args.limit ?? 30).map((w) => describeWorkout(w, ex, args.detailed ?? true)),
      };
    },
  },
  {
    name: 'get_exercise_history',
    title: 'Histórico de um exercício',
    description:
      'Evolução de um exercício: melhor série de cada treino, 1RM estimado (Epley), volume e recordes pessoais. Informe exercise_id (de search_exercises) ou o nome. Cada série vem com workout_id, exercise_index e set_index, que edit_workout usa para corrigir erros de digitação.',
    inputSchema: {
      type: 'object',
      properties: { exercise_id: { type: 'string' }, name: { type: 'string', description: 'Nome em português, ex.: "supino reto barra"' }, limit: { type: 'integer', minimum: 1, maximum: 100, default: 20 } },
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args) => {
      const ex = exerciseMap(state);
      let id = args.exercise_id;
      if (!id && args.name) id = D.searchExercises(Object.values(ex), args.name)[0]?.id;
      if (!id || !ex[id]) throw new ToolError('Exercício não encontrado. Use search_exercises para achar o id.');
      const history = ((state.workouts ?? []) as Json[]).filter((w) => w.endedAt).sort((a, b) => String(b.startedAt).localeCompare(String(a.startedAt)));
      const sessions = [];
      for (const w of history) {
        const located = w.exercises.flatMap((e: Json, ei: number) =>
          e.exerciseId === id ? e.sets.map((s: Json, si: number) => ({ s, ei, si })).filter((x: Json) => D.isWorkingSet(x.s)) : [],
        );
        const sets = located.map((x: Json) => x.s);
        if (!sets.length) continue;
        const best = sets.reduce((a: Json, b: Json) => (D.estimate1RM(b.weightKg ?? 0, b.reps ?? 0) > D.estimate1RM(a.weightKg ?? 0, a.reps ?? 0) ? b : a));
        sessions.push({
          date: String(w.startedAt).slice(0, 10),
          workout: w.name,
          workout_id: w.id,
          sets: located.map((x: Json) => ({ exercise_index: x.ei, set_index: x.si, kg: x.s.weightKg, reps: x.s.reps, seconds: x.s.durationSec, rpe: x.s.rpe })),
          best_set: { kg: best.weightKg, reps: best.reps },
          est_1rm_kg: r1(D.estimate1RM(best.weightKg ?? 0, best.reps ?? 0)),
          volume_kg: r0(sets.reduce((s: number, x: Json) => s + (x.weightKg ?? 0) * (x.reps ?? 0), 0)),
        });
        if (sessions.length >= (args.limit ?? 20)) break;
      }
      const pr = D.personalRecords(history, id);
      return { exercise: { id, name: ex[id].name, primary: ex[id].primary, equipment: ex[id].equipment }, personal_records: pr, sessions };
    },
  },
  {
    name: 'get_routines',
    title: 'Rotinas de treino',
    description: 'Rotinas salvas no modo Treino, por pasta, com exercícios, séries, faixa de repetições e descanso.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: true,
    run: (state) => {
      const ex = exerciseMap(state);
      return { routines: Object.values(state.routines ?? {}).map((r) => routineOut(r, ex)) };
    },
  },
  {
    name: 'get_supplements',
    title: 'Suplementação',
    description: 'Protocolo de suplementos, vitaminas e remédios cadastrado no app e as doses marcadas num dia (padrão: hoje). O app só registra remédios; não sugira doses de medicamentos.',
    inputSchema: { type: 'object', properties: { date: DATE }, additionalProperties: false },
    readOnly: true,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      const taken = state.supplementLog?.[date] ?? {};
      return {
        date,
        supplements: (Object.values(state.supplements ?? {}) as Json[])
          .filter((s) => !s.archived)
          .map((s) => ({ ...s, doses_taken: taken[s.id] ?? 0 })),
      };
    },
  },
  {
    name: 'search_foods',
    title: 'Buscar alimentos',
    description:
      'Busca primeiro nos alimentos da conta (Tabela TACO completa, suplementos e o que o usuário cadastrou ou escaneou, com sinônimos regionais) e depois na base de alimentos do HeavyFactor (produtos vendidos no Brasil com código de barras, do Open Food Facts, e rótulos conferidos), em from_catalog. Devolve id e valores por 100 g; o id de qualquer lista serve em log_foods, save_saved_meal, save_recipe e set_favorite (alimento da base é copiado para a conta ao usar). editable indica se dá para corrigir com update_food. Para um código de barras use lookup_barcode.',
    inputSchema: {
      type: 'object',
      properties: { query: { type: 'string', minLength: 2 }, limit: { type: 'integer', minimum: 1, maximum: 30, default: 10 } },
      required: ['query'],
      additionalProperties: false,
    },
    readOnly: true,
    prefetch: (args, catalog) => catalog.search(String(args.query ?? ''), Math.min(Number(args.limit ?? 10), 30)),
    run: (state, args, ctx) => {
      const limit = args.limit ?? 10;
      const local = Object.values(allFoods(state));
      const found = D.searchFoods(local, String(args.query)).slice(0, limit);
      const knownIds = new Set(local.map((f: Json) => f.id));
      const knownCodes = new Set(local.filter((f: Json) => f.barcode && !f.archived).map((f: Json) => String(f.barcode).replace(/^0+/, '')));
      const hits = (ctx.prefetched ?? []) as CatalogHit[];
      const fromCatalog = hits
        .filter((h) => !knownIds.has(h.id) && !(h.barcode && knownCodes.has(h.barcode.replace(/^0+/, ''))))
        .slice(0, limit)
        .map(catalogOut);
      return {
        foods: found.map((f: Json) => ({
          id: f.id,
          name: f.name,
          brand: f.brand,
          source: f.source,
          per100g: labelOut(f.per100g),
          editable: Boolean(state.customFoods?.[f.id]),
          ...(macroKcalCheck(f.per100g).warning ? { warning: macroKcalCheck(f.per100g).warning } : {}),
          serving: f.servingGrams ? { grams: f.servingGrams, description: f.servingDescription } : undefined,
          ...((): Json => {
            const preps = (D.preparationsFor(f, measuredFactors(state, f.id)) as Json[]).filter((p) => !p.base).map((p) => p.prep);
            return preps.length ? { can_weigh_as: preps } : {};
          })(),
        })),
        from_catalog: fromCatalog,
        ...(ctx.prefetched === undefined ? { note: CATALOG_DOWN } : {}),
      };
    },
  },
  {
    name: 'lookup_barcode',
    title: 'Buscar pelo código de barras',
    description:
      'Procura um produto pelo código de barras (EAN-13, EAN-8 ou UPC): primeiro nos alimentos da conta, depois na base do HeavyFactor (rótulos conferidos por usuários, Open Food Facts do Brasil). Devolve o id para log_foods. Se não achar, peça a tabela nutricional e use create_food com o barcode.',
    inputSchema: {
      type: 'object',
      properties: { barcode: { type: 'string', pattern: '^[0-9 ]{6,20}$' } },
      required: ['barcode'],
      additionalProperties: false,
    },
    readOnly: true,
    prefetch: (args, catalog) => catalog.byBarcode(String(args.barcode ?? '').replace(/\D/g, '')),
    run: (state, args, ctx) => {
      const code = String(args.barcode).replace(/\D/g, '');
      if (code.length < 6 || code.length > 14) throw new ToolError('Código de barras inválido (6 a 14 dígitos).');
      const key = code.replace(/^0+/, '');
      const mine = (Object.values(state.customFoods ?? {}) as Json[]).find((f) => f.barcode && !f.archived && String(f.barcode).replace(/^0+/, '') === key);
      if (mine) {
        return { found: true, where: 'conta', food: { id: mine.id, name: mine.name, brand: mine.brand, per100g: labelOut(mine.per100g), editable: true, serving: mine.servingGrams ? { grams: mine.servingGrams, description: mine.servingDescription } : undefined } };
      }
      if (ctx.prefetched === undefined) return { found: false, note: 'A base de alimentos do HeavyFactor não respondeu agora. Tente de novo ou cadastre com create_food.' };
      const hits = ctx.prefetched as CatalogHit[];
      if (!hits.length) return { found: false, barcode: code, next: 'Peça a foto da tabela nutricional e cadastre com create_food, informando o barcode.' };
      return { found: true, where: 'base HeavyFactor', food: catalogOut(hits[0]), ...(hits.length > 1 ? { others: hits.slice(1).map(catalogOut) } : {}) };
    },
  },
  {
    name: 'get_food_tips',
    title: 'Dicas do alimento',
    description:
      'Dicas de limpeza, armazenamento e preparo que o app mostra na tela do alimento (frutas, verduras e legumes, arroz e arsênio, casca da maçã, feijão sem gases e bem cozido, batata verde, mandioca), cada uma com fonte. Informe food_id (de search_foods ou lookup_barcode) ou só o nome. Use estas dicas, com as fontes, em vez de recomendar cortar alimentos sem evidência.',
    inputSchema: {
      type: 'object',
      properties: { food_id: { type: 'string' }, name: { type: 'string', minLength: 2, maxLength: 120 } },
      additionalProperties: false,
    },
    readOnly: true,
    prefetch: (args, catalog) => (isCatalogId(args.food_id) ? catalog.items([args.food_id]) : Promise.resolve([])),
    run: (state, args, ctx) => {
      let food: Json = args.food_id ? allFoods(state)[args.food_id] : undefined;
      if (!food && args.food_id) {
        const hit = ((ctx.prefetched ?? []) as CatalogHit[]).find((h) => h.id === args.food_id);
        if (hit) food = { name: hit.name, category: hit.category ?? undefined, kind: 'food' };
      }
      if (!food && args.name) food = { name: String(args.name), kind: 'food' };
      if (!food) throw new ToolError('Informe food_id (de search_foods) ou name.');
      const tips = D.tipsFor(food) as Json[];
      return {
        food: food.name,
        tips: tips.map((t) => ({ kind: D.FOOD_TIP_KIND_LABEL[t.kind], title: t.title, text: t.text, sources: t.sources })),
        ...(tips.length ? {} : { note: 'O app não tem dicas específicas para este alimento.' }),
      };
    },
  },
  {
    name: 'search_exercises',
    title: 'Buscar exercícios',
    description:
      'Busca na biblioteca de exercícios do app (em português) e nos exercícios criados pelo usuário. Filtros opcionais: muscle (peito, costas, trapezio, lombar, ombros, biceps, triceps, antebraco, quadriceps, posteriores, gluteos, panturrilha, abdomen, cardio) e equipment.',
    inputSchema: {
      type: 'object',
      properties: {
        query: { type: 'string', default: '' },
        muscle: { type: 'string', enum: Object.keys(D.MUSCLE_LABEL) },
        equipment: { type: 'string', enum: Object.keys(D.EQUIPMENT_LABEL) },
        limit: { type: 'integer', minimum: 1, maximum: 50, default: 15 },
      },
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args) => {
      const list = D.searchExercises(Object.values(exerciseMap(state)), args.query ?? '', args.muscle, args.equipment);
      return { exercises: list.slice(0, args.limit ?? 15).map((e: Json) => ({ id: e.id, name: e.name, primary: e.primary, secondary: e.secondary, equipment: e.equipment, kind: e.kind, custom: e.custom })) };
    },
  },

  // ----- escrita -----
  {
    name: 'log_foods',
    title: 'Registrar refeição',
    description:
      'Adiciona alimentos ao diário numa refeição (breakfast=café da manhã, lunch=almoço, snack=lanche, dinner=jantar, supper=ceia). Para cada item, informe food_id (de search_foods) e gramas; se o alimento não existir na base, informe name e per100g (kcal, protein, carbs, fat e, se souber, fibra, açúcares totais e adicionados, sódio em mg e micronutrientes do rótulo) para cadastrá-lo. Peso cru × pronto: pesou o prato pronto (airfryer, grelhado, cozido)? Informe preparation e os gramas da balança; o app converte para o peso de referência do alimento. Receita (food_id recipe-…): grams são gramas prontos, ou use servings (porções da receita). Confirme com o usuário antes de registrar.',
    inputSchema: {
      type: 'object',
      properties: {
        date: DATE,
        meal: { type: 'string', enum: MEAL_KEYS },
        items: {
          type: 'array',
          minItems: 1,
          maxItems: 30,
          items: {
            type: 'object',
            properties: {
              food_id: { type: 'string' },
              name: { type: 'string', minLength: 2, maxLength: 120 },
              brand: { type: 'string', maxLength: 80 },
              per100g: { ...PER100G, required: ['kcal', 'protein', 'carbs', 'fat'] },
              grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000, description: 'Gramas como pesados (prontos, se informar preparation ou se for receita)' },
              servings: {
                type: 'number',
                exclusiveMinimum: 0,
                maximum: 20,
                description: 'Em vez de grams: quantas porções (receita: porção pronta da receita; alimento: a porção do cadastro)',
              },
              preparation: { type: 'string', enum: PREP_KEYS, description: PREP_DESCRIPTION },
              weighed_whole: {
                type: 'boolean',
                description: 'Fruta pesada inteira, com casca (banana, laranja, abacaxi, melancia…): grams é o peso com casca e o app desconta a parte que não se come, como a opção "g com casca" do app.',
              },
              note: { type: 'string', maxLength: 60, description: 'Como foi medido, ex.: "2 conchas"' },
            },
            additionalProperties: false,
          },
        },
      },
      required: ['meal', 'items'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      if (!MEAL_KEYS.includes(args.meal)) throw new ToolError('Refeição inválida.');
      const foods = allFoods(state);
      const customFoods = { ...(state.customFoods ?? {}) };
      const added: Json[] = [];
      const newEntries: Json[] = [];
      for (const item of args.items as Json[]) {
        if (item.grams === undefined && item.servings === undefined) throw new ToolError('Cada item precisa de grams ou servings.');
        if (item.grams !== undefined && item.servings !== undefined) throw new ToolError('Informe grams ou servings, não os dois.');
        if (item.grams !== undefined && !(item.grams > 0 && item.grams <= 5000)) throw new ToolError('Gramas devem estar entre 0 e 5000.');
        if (item.servings !== undefined && !(item.servings > 0 && item.servings <= 20)) throw new ToolError('servings deve estar entre 0 e 20.');
        if (item.preparation && item.weighed_whole) throw new ToolError('Use preparation ou weighed_whole, não os dois.');
        if (item.servings !== undefined && item.weighed_whole) throw new ToolError('weighed_whole pede grams (o peso com casca).');
        let food = item.food_id ? foods[item.food_id] : undefined;
        if (item.food_id && !food) throw new ToolError(`Alimento ${item.food_id} não existe. Use search_foods ou lookup_barcode, ou informe name e per100g.`);
        if (!food) {
          if (!item.name || !item.per100g) throw new ToolError('Cada item precisa de food_id, ou de name e per100g.');
          const p = item.per100g;
          food = {
            id: ctx.newId(),
            name: String(item.name).trim(),
            ...(item.brand ? { brand: String(item.brand).trim() } : {}),
            source: 'ai',
            kind: 'food',
            per100g: cleanNutrients(p),
            createdAt: ctx.nowIso,
          };
          customFoods[food.id] = food;
          foods[food.id] = food;
        }
        if (item.servings !== undefined && !(food.servingGrams > 0)) {
          throw new ToolError(`${food.name} não tem porção cadastrada: informe grams.`);
        }
        const weighed = item.servings !== undefined ? Math.round(item.servings * food.servingGrams * 10) / 10 : item.grams;
        let grams = weighed;
        let whole: Json = {};
        if (item.preparation) {
          grams = gramsFromPreparation(state, food, item.preparation, weighed);
          if (!(grams > 0 && grams <= 10000)) throw new ToolError('Peso convertido fora do limite.');
          const label = D.prepMeasureLabel(item.preparation);
          // iPhone: mesma medida da tela de porção ("g pronto – airfryer/assado"); Expo: anotação.
          whole = isSwiftState(state) ? { portion: label, quantity: weighed } : { note: item.note ? String(item.note) : `${weighed} ${label}` };
        } else if (item.servings !== undefined && !item.note) {
          const what = food.kind === 'recipe' ? 'porção' : food.servingDescription || 'porção';
          whole = { note: `${item.servings} × ${what} (${Math.round(weighed)} g)` };
        }
        if (item.weighed_whole) {
          const f = D.edibleFraction(food);
          if (!f) throw new ToolError(`${food.name} não tem a opção de peso com casca (só frutas frescas como banana, laranja, abacaxi e melancia).`);
          grams = Math.round(item.grams * f * 10) / 10;
          // iPhone: mesma medida da tela de porção; Expo: anotação no lançamento.
          whole = isSwiftState(state)
            ? { portion: D.WHOLE_FRUIT_LABEL, quantity: item.grams }
            : { note: item.note ? String(item.note) : `${item.grams} ${D.WHOLE_FRUIT_LABEL}` };
        }
        const entry = { id: ctx.newId(), date, meal: args.meal, foodId: food.id, grams, ...(item.note ? { note: String(item.note) } : {}), ...whole };
        newEntries.push(entry);
        const check = item.per100g ? macroKcalCheck(food.per100g) : undefined;
        added.push({ entry_id: entry.id, food: food.name, grams: entry.grams, ...(item.weighed_whole ? { weighed_with_peel: item.grams } : {}), ...(item.preparation ? { weighed_prepared: weighed, preparation: item.preparation } : {}), ...(item.servings !== undefined ? { servings: item.servings } : {}), ...macros(D.scaleNutrients(food.per100g, entry.grams)), ...(check?.warning ? { warning: check.warning } : {}) });
      }
      state.customFoods = customFoods;
      state.entries = [...(state.entries ?? []), ...newEntries];
      return {
        added,
        day_totals: macros(D.dayTotals(entriesByDate(state)[date], foods)),
        day_target: dayTargetFor(state, ctx, date),
      };
    },
  },
  {
    name: 'delete_diary_entries',
    title: 'Apagar lançamentos do diário',
    description: 'Remove lançamentos do diário pelos entry_id (de get_diary). Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: { entry_ids: { type: 'array', items: { type: 'string' }, minItems: 1, maxItems: 50 } },
      required: ['entry_ids'],
      additionalProperties: false,
    },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const ids = new Set<string>(args.entry_ids);
      const before = (state.entries ?? []).length;
      state.entries = (state.entries ?? []).filter((e: Json) => !ids.has(e.id));
      const removed = before - state.entries.length;
      if (!removed) throw new ToolError('Nenhum lançamento com esses ids.');
      return { removed };
    },
  },
  {
    name: 'log_weight',
    title: 'Registrar peso',
    description: 'Registra (ou substitui) a pesagem de um dia em kg. O peso do perfil (e com ele a meta de proteína) segue o peso de tendência, a média móvel das pesagens, e não a pesagem do dia, a menos que o usuário tenha desligado "Metas acompanham o peso" no app.',
    inputSchema: {
      type: 'object',
      properties: { date: DATE, kg: { type: 'number', minimum: 25, maximum: 350 } },
      required: ['kg'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      if (!(args.kg >= 25 && args.kg <= 350)) throw new ToolError('Peso fora da faixa (25–350 kg).');
      const kg = Math.round(args.kg * 100) / 100;
      const old = ((state.weights ?? []) as Json[]).find((w) => w.date === date);
      const weights = ((state.weights ?? []) as Json[]).filter((w) => w.date !== date);
      // O app de iPhone marca a origem da pesagem; mantém o formato que já existe.
      weights.push(old && 'source' in old ? { date, kg, source: 'manual' } : { date, kg });
      weights.sort((a, b) => a.date.localeCompare(b.date));
      state.weights = weights;
      applyTrendToProfile(state);
      const t = targetsFor(state, ctx);
      return { saved: { date, kg }, trend_kg: trendKg(state), profile_weight_kg: state.profile?.weightKg, targets: t?.targets };
    },
  },
  {
    name: 'update_goals',
    title: 'Ajustar objetivo e metas',
    description:
      'Muda o objetivo e os parâmetros que definem as metas: goal (bulk = ganho de massa magra, recomp = recomposição, cut = definição), protein_per_kg (1,6–2,2 g/kg tem melhor evidência), activity, training_level (define o ritmo de ganho no bulk), meals_per_day, training_days por semana, carb_cycling e kcal_adjustment (ajuste manual em kcal/dia sobre a fórmula; só no Android, web e desktop). O app recalcula kcal e macros; devolve as metas antes e depois. No iPhone as metas seguem o último check-in semanal (gasto do check-in) e só são recalculadas quando o objetivo, o ritmo, a proteína ou o programa de macros mudam. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        goal: { type: 'string', enum: ['bulk', 'recomp', 'cut'] },
        protein_per_kg: { type: 'number', minimum: 1.2, maximum: 3.3 },
        activity: { type: 'string', enum: Object.keys(D.ACTIVITY_FACTORS) },
        training_level: { type: 'string', enum: Object.keys(D.TRAINING_LEVELS) },
        meals_per_day: { type: 'integer', minimum: 1, maximum: 8 },
        training_days: { type: 'integer', minimum: 0, maximum: 7 },
        carb_cycling: { type: 'boolean' },
        kcal_adjustment: { type: 'number', minimum: -1000, maximum: 1000 },
      },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      requireProfile(state);
      const before = targetsFor(state, ctx)?.targets;
      const p = { ...state.profile };
      if (args.goal) p.goal = args.goal;
      if (args.protein_per_kg !== undefined) p.proteinPerKg = Math.round(args.protein_per_kg * 10) / 10;
      if (args.activity) p.activity = args.activity;
      if (args.training_level) p.trainingLevel = args.training_level;
      if (args.meals_per_day !== undefined) p.mealsPerDay = args.meals_per_day;
      if (args.training_days !== undefined) p.trainingDays = args.training_days;
      if (args.carb_cycling !== undefined) p.carbCycling = args.carb_cycling;
      if (args.kcal_adjustment !== undefined) p.kcalAdjustment = Math.round(args.kcal_adjustment);
      const old = state.profile;
      state.profile = p;
      recordGoalPeriod(state, old, ctx);
      const after = targetsFor(state, ctx);
      return { before, after: after?.targets, explanation: after?.explanation };
    },
  },
  {
    name: 'save_routine',
    title: 'Criar ou editar rotina',
    description:
      'Cria uma rotina de treino no modo Treino do app, ou substitui uma existente se routine_id for informado. Use ids de search_exercises. Para montar um programa com vários dias, chame uma vez por dia usando a mesma pasta (folder). Confirme com o usuário antes de salvar.',
    inputSchema: {
      type: 'object',
      properties: {
        routine_id: { type: 'string' },
        name: { type: 'string', minLength: 1, maxLength: 60 },
        folder: { type: 'string', maxLength: 40 },
        exercises: {
          type: 'array',
          minItems: 1,
          maxItems: 20,
          items: {
            type: 'object',
            properties: {
              exercise_id: { type: 'string' },
              sets: { type: 'integer', minimum: 1, maximum: 10 },
              rep_min: { type: 'integer', minimum: 1, maximum: 100 },
              rep_max: { type: 'integer', minimum: 1, maximum: 100 },
              rest_sec: { type: 'integer', minimum: 0, maximum: 600, default: 90 },
              superset_id: { type: 'string', description: 'Mesmo valor em exercícios seguidos forma um superset' },
            },
            required: ['exercise_id', 'sets', 'rep_min', 'rep_max'],
            additionalProperties: false,
          },
        },
      },
      required: ['name', 'exercises'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const ex = exerciseMap(state);
      const routines = { ...(state.routines ?? {}) };
      const existing = args.routine_id ? routines[args.routine_id] : undefined;
      if (args.routine_id && !existing) throw new ToolError('Rotina não encontrada. Use get_routines para ver os ids.');
      const exercises = (args.exercises as Json[]).map((e) => {
        if (!ex[e.exercise_id]) throw new ToolError(`Exercício ${e.exercise_id} não existe. Use search_exercises.`);
        const lo = Math.min(e.rep_min, e.rep_max);
        const hi = Math.max(e.rep_min, e.rep_max);
        return {
          exerciseId: e.exercise_id,
          sets: e.sets,
          repRange: [lo, hi],
          restSec: e.rest_sec ?? 90,
          ...(e.superset_id ? { supersetId: e.superset_id } : {}),
          uid: uid(ctx),
        };
      });
      const routine = {
        id: existing?.id ?? ctx.newId(),
        name: String(args.name).trim(),
        exercises,
        ...(args.folder ? { folder: String(args.folder).trim() } : existing?.folder ? { folder: existing.folder } : {}),
        createdAt: existing?.createdAt ?? ctx.nowIso,
      };
      routines[routine.id] = routine;
      state.routines = routines;
      // O app Expo guarda a ordem das pastas; uma pasta nova entra no fim.
      if (routine.folder && state.settings && Array.isArray(state.settings.routineFolders) && !state.settings.routineFolders.includes(routine.folder)) {
        state.settings = { ...state.settings, routineFolders: [...state.settings.routineFolders, routine.folder] };
      }
      return { saved: routineOut(routine, ex), created: !existing };
    },
  },
  {
    name: 'edit_workout',
    title: 'Corrigir treino registrado',
    description:
      'Corrige um treino já registrado: nome, anotações, e séries (kg, repetições, tipo, RPE, segundos, km) ou apaga séries e exercícios. Use workout_id, exercise_index e set_index de get_workouts ou get_exercise_history. Útil para erros de digitação que inflam recordes (ex.: 35 × 511). Mostre ao usuário o antes e o depois e confirme antes de gravar.',
    inputSchema: {
      type: 'object',
      properties: {
        workout_id: { type: 'string' },
        name: { type: 'string', minLength: 1, maxLength: 60 },
        notes: { type: 'string', maxLength: 500 },
        set_changes: {
          type: 'array',
          maxItems: 100,
          items: {
            type: 'object',
            properties: {
              exercise_index: { type: 'integer', minimum: 0 },
              set_index: { type: 'integer', minimum: 0 },
              kg: { type: ['number', 'null'], minimum: 0, maximum: 1000, description: 'null apaga a carga' },
              reps: { type: ['integer', 'null'], minimum: 0, maximum: 1000 },
              type: { type: 'string', enum: ['warmup', 'normal', 'failure', 'drop'] },
              rpe: { type: ['number', 'null'], minimum: 6, maximum: 10 },
              seconds: { type: ['integer', 'null'], minimum: 0, maximum: 86400 },
              km: { type: ['number', 'null'], minimum: 0, maximum: 500 },
              delete: { type: 'boolean', description: 'Apaga a série' },
            },
            required: ['exercise_index', 'set_index'],
            additionalProperties: false,
          },
        },
        remove_exercise_indexes: { type: 'array', items: { type: 'integer', minimum: 0 }, maxItems: 30 },
      },
      required: ['workout_id'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args) => {
      const workouts = [...((state.workouts ?? []) as Json[])];
      const index = workouts.findIndex((w) => w.id === args.workout_id);
      if (index < 0) throw new ToolError('Treino não encontrado. Use get_workouts para ver os ids.');
      const ex = exerciseMap(state);
      const original = workouts[index];
      const w = structuredClone(original);
      const changed: Json[] = [];
      const toDelete = new Map<number, Set<number>>();
      for (const c of (args.set_changes ?? []) as Json[]) {
        const e = w.exercises[c.exercise_index];
        const set = e?.sets?.[c.set_index];
        if (!set) throw new ToolError(`Série ${c.exercise_index}/${c.set_index} não existe nesse treino.`);
        const before = setOut(set);
        if (c.delete) {
          if (!toDelete.has(c.exercise_index)) toDelete.set(c.exercise_index, new Set());
          toDelete.get(c.exercise_index)!.add(c.set_index);
          changed.push({ exercise: ex[e.exerciseId]?.name ?? e.exerciseId, exercise_index: c.exercise_index, set_index: c.set_index, before, deleted: true });
          continue;
        }
        const put = (key: string, value: unknown, round: (n: number) => number) => {
          if (value === undefined) return;
          if (value === null) delete set[key];
          else set[key] = round(value as number);
        };
        put('weightKg', c.kg, (n) => Math.round(n * 100) / 100);
        put('reps', c.reps, Math.round);
        put('rpe', c.rpe, (n) => Math.round(n * 2) / 2);
        put('durationSec', c.seconds, Math.round);
        put('distanceKm', c.km, (n) => Math.round(n * 1000) / 1000);
        if (c.type) set.type = c.type;
        changed.push({ exercise: ex[e.exerciseId]?.name ?? e.exerciseId, exercise_index: c.exercise_index, set_index: c.set_index, before, after: setOut(set) });
      }
      for (const [ei, sets] of toDelete) w.exercises[ei].sets = w.exercises[ei].sets.filter((_: Json, si: number) => !sets.has(si));
      const removeExercises = new Set<number>(args.remove_exercise_indexes ?? []);
      for (const ei of removeExercises) if (!w.exercises[ei]) throw new ToolError(`Exercício ${ei} não existe nesse treino.`);
      // Exercício que ficou sem séries sai do treino.
      const removed = w.exercises.filter((e: Json, ei: number) => removeExercises.has(ei) || !e.sets.length).map((e: Json) => ex[e.exerciseId]?.name ?? e.exerciseId);
      w.exercises = w.exercises.filter((e: Json, ei: number) => !removeExercises.has(ei) && e.sets.length);
      if (args.name !== undefined) w.name = String(args.name).trim();
      if (args.notes !== undefined) {
        if (String(args.notes).trim()) w.notes = String(args.notes).trim();
        else delete w.notes;
      }
      if (!changed.length && !removed.length && args.name === undefined && args.notes === undefined) throw new ToolError('Nada para mudar.');
      if (!w.exercises.length) throw new ToolError('O treino ficaria sem exercícios. Para isso, apague o treino no app.');
      workouts[index] = w;
      state.workouts = workouts;
      return { changed_sets: changed, removed_exercises: removed, workout: describeWorkout(w, ex, true) };
    },
  },
  {
    name: 'update_food',
    title: 'Corrigir alimento cadastrado',
    description:
      'Corrige um alimento (nome, marca, valores por 100 g, incluindo açúcares totais (sugars) e adicionados (addedSugars), gorduras saturadas/trans, sódio e os micronutrientes do rótulo como calcium, vitaminD, magnesium, iron e potassium, porção). Só os campos informados mudam (para completar um alimento, informe só o que falta, ex.: per100g: { addedSugars: 12 }); o diário passa a usar os valores novos em todos os dias. Alimento da TACO ou da base do HeavyFactor vira uma cópia do usuário com o mesmo id, como no app (a base de todos não muda). Avisa quando as kcal não batem com 4×proteína + 4×carboidrato + 9×gordura. Confirme com o usuário antes de gravar.',
    inputSchema: {
      type: 'object',
      properties: {
        food_id: { type: 'string' },
        name: { type: 'string', minLength: 2, maxLength: 120 },
        brand: { type: 'string', maxLength: 80, description: 'Texto vazio remove a marca' },
        per100g: PER100G,
        serving_grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000 },
        serving_description: { type: 'string', maxLength: 60 },
      },
      required: ['food_id'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const custom = state.customFoods ?? {};
      let old = custom[args.food_id];
      if (!old) {
        // Base (TACO) editada vira cópia do usuário com o mesmo id, como o app faz.
        const base = (D.TACO_FOODS as Json[]).find((f) => f.id === args.food_id);
        if (!base) throw new ToolError('Alimento não encontrado. Use search_foods para achar o id (receitas mudam com save_recipe).');
        const { liquid, highIn, sharedId, sharedStatus, ...rest } = structuredClone(base);
        old = { ...rest, ...(isSwiftState(state) ? {} : { ...(liquid ? { liquid } : {}), ...(highIn ? { highIn } : {}) }), createdAt: ctx.nowIso };
        void sharedId;
        void sharedStatus;
      }
      const food = structuredClone(old);
      if (args.name !== undefined) food.name = String(args.name).trim();
      if (args.brand !== undefined) {
        if (String(args.brand).trim()) food.brand = String(args.brand).trim();
        else delete food.brand;
      }
      if (args.per100g) {
        food.per100g = cleanNutrients({ ...food.per100g, ...cleanNutrients(args.per100g) });
      }
      if (args.serving_grams !== undefined) food.servingGrams = args.serving_grams;
      if (args.serving_description !== undefined) food.servingDescription = String(args.serving_description).trim();
      state.customFoods = { ...custom, [food.id]: food };
      const uses = ((state.entries ?? []) as Json[]).filter((e) => e.foodId === food.id).length;
      return {
        before: { name: old.name, brand: old.brand, per100g: old.per100g, serving_grams: old.servingGrams },
        after: { name: food.name, brand: food.brand, per100g: food.per100g, serving_grams: food.servingGrams },
        check: macroKcalCheck(food.per100g),
        diary_entries_affected: uses,
        today_totals: macros(D.dayTotals(entriesByDate(state)[ctx.today] ?? [], allFoods(state))),
      };
    },
  },
  {
    name: 'create_custom_exercise',
    title: 'Criar exercício',
    description: 'Cria um exercício personalizado quando ele não existe na biblioteca (confira antes com search_exercises).',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string', minLength: 2, maxLength: 60 },
        primary: { type: 'string', enum: Object.keys(D.MUSCLE_LABEL) },
        secondary: { type: 'array', items: { type: 'string', enum: Object.keys(D.MUSCLE_LABEL) }, maxItems: 5, default: [] },
        equipment: { type: 'string', enum: Object.keys(D.EQUIPMENT_LABEL) },
        kind: { type: 'string', enum: ['weight_reps', 'bodyweight_reps', 'duration'], default: 'weight_reps' },
      },
      required: ['name', 'primary', 'equipment'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      if (!(args.primary in D.MUSCLE_LABEL) || !(args.equipment in D.EQUIPMENT_LABEL)) throw new ToolError('Músculo ou equipamento inválido.');
      const exercise = {
        id: `custom-${ctx.newId()}`,
        name: String(args.name).trim(),
        primary: args.primary,
        secondary: (args.secondary ?? []).filter((m: string) => m in D.MUSCLE_LABEL && m !== args.primary),
        equipment: args.equipment,
        kind: args.kind ?? 'weight_reps',
        custom: true,
      };
      state.customExercises = { ...(state.customExercises ?? {}), [exercise.id]: exercise };
      return { created: exercise };
    },
  },
  // ----- pratos, receitas e alimentos -----
  {
    name: 'list_saved_meals',
    title: 'Pratos salvos',
    description:
      'Pratos salvos (combos de alimentos registrados de uma vez, como "arroz, feijão e frango"), com itens, gramas, kcal e macros. Use o id em log_saved_meal, save_saved_meal ou delete_saved_meal.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: true,
    run: (state) => {
      const foods = allFoods(state);
      return { saved_meals: savedMealList(state).map((m) => savedMealOut(m, foods)) };
    },
  },
  {
    name: 'save_saved_meal',
    title: 'Criar ou editar prato salvo',
    description:
      'Cria um prato salvo, ou edita um existente se meal_id for informado (o que não for informado continua como está). Cada item precisa de food_id (de search_foods, create_food ou de uma receita) e gramas. meal indica a refeição em que ele costuma entrar (aparece primeiro nela). Lote de marmitas no iPhone (receita em lote): itens com o peso CRU, cooked_weight_g = peso total depois de pronto e servings = em quantas porções dividiu; o app calcula por grama pronto. O peso pronto pode ser informado ou corrigido depois (0 apaga). No app Android/web use save_recipe. Confirme com o usuário antes de salvar.',
    inputSchema: {
      type: 'object',
      properties: {
        meal_id: { type: 'string' },
        name: { type: 'string', minLength: 1, maxLength: 80 },
        meal: { type: 'string', enum: MEAL_KEYS },
        items: {
          type: 'array',
          minItems: 1,
          maxItems: 30,
          items: {
            type: 'object',
            properties: { food_id: { type: 'string' }, grams: { type: 'number', exclusiveMinimum: 0, maximum: 20000 } },
            required: ['food_id', 'grams'],
            additionalProperties: false,
          },
        },
        cooked_weight_g: { type: 'number', minimum: 0, maximum: 50000, description: 'Lote (iPhone): peso total depois de pronto, sem a panela; 0 apaga' },
        servings: { type: 'integer', minimum: 1, maximum: 50, description: 'Lote (iPhone): em quantas porções foi dividido' },
      },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const foods = allFoods(state);
      const existing = args.meal_id ? savedMealList(state).find((m) => m.id === args.meal_id) : undefined;
      if (args.meal_id && !existing) throw new ToolError('Prato não encontrado. Use list_saved_meals.');
      if (!existing && (!args.name || !args.items)) throw new ToolError('Prato novo precisa de name e items.');
      for (const i of (args.items ?? []) as Json[]) {
        if (!foods[i.food_id]) throw new ToolError(`Alimento ${i.food_id} não existe. Use search_foods ou create_food.`);
        if (!(i.grams > 0 && i.grams <= 20000)) throw new ToolError('Gramas devem estar entre 0 e 20000.');
      }
      if (args.meal && !MEAL_KEYS.includes(args.meal)) throw new ToolError('Refeição inválida.');
      const batchArgs = args.cooked_weight_g !== undefined || args.servings !== undefined;
      if (batchArgs && !isSwiftState(state)) {
        throw new ToolError('No app Android/web o lote com peso final é uma receita: use save_recipe com cooked_weight_g e servings.');
      }
      const id = existing?.id ?? ctx.newId();
      const name = args.name !== undefined ? String(args.name).trim() : existing.name;
      let saved: Json;
      if (isSwiftState(state)) {
        const cooked = args.cooked_weight_g !== undefined ? (args.cooked_weight_g > 0 ? r1(args.cooked_weight_g) : undefined) : existing?.cookedWeight;
        const servings = args.servings !== undefined ? (args.servings > 1 ? args.servings : undefined) : existing?.servings;
        saved = {
          id,
          name,
          items: args.items ? (args.items as Json[]).map((i) => ({ id: ctx.newId(), foodId: i.food_id, grams: r1(i.grams) })) : existing.items,
          ...(args.meal ? { meal: args.meal } : existing?.meal ? { meal: existing.meal } : {}),
          createdAt: existing?.createdAt ?? ctx.nowIso,
          ...(existing?.lastUsedAt ? { lastUsedAt: existing.lastUsedAt } : {}),
          ...(cooked ? { cookedWeight: cooked } : {}),
          ...(servings ? { servings } : {}),
        };
        state.savedMeals = { ...(state.savedMeals ?? {}), [id]: saved };
      } else {
        saved = { ...(existing ?? {}), id, name, items: args.items ? (args.items as Json[]).map((i) => ({ foodId: i.food_id, grams: r1(i.grams) })) : existing.items };
        const list = Array.isArray(state.savedMeals) ? state.savedMeals : [];
        state.savedMeals = existing ? list.map((m: Json) => (m.id === id ? saved : m)) : [...list, saved];
      }
      return { saved: savedMealOut(saved, foods), created: !existing };
    },
  },
  {
    name: 'delete_saved_meal',
    title: 'Apagar prato salvo',
    description: 'Apaga um prato salvo. O que já foi registrado no diário continua lá. Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { meal_id: { type: 'string' } }, required: ['meal_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const m = savedMealList(state).find((x) => x.id === args.meal_id);
      if (!m) throw new ToolError('Prato não encontrado. Use list_saved_meals.');
      if (Array.isArray(state.savedMeals)) state.savedMeals = state.savedMeals.filter((x: Json) => x.id !== m.id);
      else {
        const rest = { ...state.savedMeals };
        delete rest[m.id];
        state.savedMeals = rest;
      }
      return { deleted: m.name };
    },
  },
  {
    name: 'log_saved_meal',
    title: 'Registrar prato salvo',
    description:
      'Registra todos os itens de um prato salvo no diário, numa refeição. scale multiplica as quantidades (ex.: 1,5 = uma vez e meia). Prato em lote (tem batch em list_saved_meals): informe servings (porções) ou cooked_grams (gramas prontos da balança); cada ingrediente entra com o peso cru equivalente. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        meal_id: { type: 'string' },
        date: DATE,
        meal: { type: 'string', enum: MEAL_KEYS },
        scale: { type: 'number', exclusiveMinimum: 0, maximum: 10, default: 1 },
        servings: { type: 'number', exclusiveMinimum: 0, maximum: 20, description: 'Lote: quantas porções do lote' },
        cooked_grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000, description: 'Lote: gramas prontos pesados na balança' },
      },
      required: ['meal_id', 'meal'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      if (!MEAL_KEYS.includes(args.meal)) throw new ToolError('Refeição inválida.');
      const m = savedMealList(state).find((x) => x.id === args.meal_id);
      if (!m) throw new ToolError('Prato não encontrado. Use list_saved_meals.');
      const b = batchInfo(m);
      const ways = [args.scale, args.servings, args.cooked_grams].filter((v) => v !== undefined).length;
      if (ways > 1) throw new ToolError('Informe só um entre scale, servings e cooked_grams.');
      if ((args.servings !== undefined || args.cooked_grams !== undefined) && !b) {
        throw new ToolError('Este prato não é um lote (sem peso pronto nem porções). Use scale, ou salve o lote com save_saved_meal (cooked_weight_g e servings).');
      }
      const scale = args.cooked_grams !== undefined ? args.cooked_grams / b!.final : args.servings !== undefined ? args.servings / b!.servings : (args.scale ?? 1);
      const foods = allFoods(state);
      const entries = (m.items as Json[]).map((i) => {
        const grams = Math.round(i.grams * scale * 10) / 10;
        // Lote: o ingrediente entra cru, com a anotação do lote (igual ao app de iPhone).
        if (b) return { id: ctx.newId(), date, meal: args.meal, foodId: i.foodId, grams, note: `${grams.toLocaleString('pt-BR', { maximumFractionDigits: 1 })} g cru · lote ${m.name}` };
        return {
          id: ctx.newId(),
          date,
          meal: args.meal,
          foodId: i.foodId,
          grams,
          ...(i.portion ? { portion: i.portion } : {}),
          ...(typeof i.quantity === 'number' ? { quantity: Math.round(i.quantity * scale * 100) / 100 } : {}),
          ...(i.note ? { note: i.note } : {}),
        };
      });
      state.entries = [...(state.entries ?? []), ...entries];
      if (isSwiftState(state) && state.savedMeals?.[m.id]) state.savedMeals = { ...state.savedMeals, [m.id]: { ...state.savedMeals[m.id], lastUsedAt: ctx.nowIso } };
      return {
        ...(b ? { batch: { cooked_grams: r1(b.final * scale), servings: r1(scale * b.servings) } } : {}),
        added: entries.map((e) => ({ entry_id: e.id, food: foods[e.foodId]?.name ?? 'alimento removido', grams: e.grams, ...macros(foods[e.foodId] ? D.scaleNutrients(foods[e.foodId].per100g, e.grams) : {}) })),
        day_totals: macros(D.dayTotals(entriesByDate(state)[date], foods)),
        day_target: dayTargetFor(state, ctx, date),
      };
    },
  },
  {
    name: 'list_recipes',
    title: 'Receitas',
    description:
      'Receitas do app Android, web e desktop: ingredientes, porções (marmitas), peso pronto e valores por 100 g e por porção. O id para o diário é food_id. No app de iPhone não há receitas; lá os pratos ficam em list_saved_meals.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: true,
    run: (state) => {
      if (isSwiftState(state)) return { recipes: [], note: 'O app de iPhone não tem receitas. Use list_saved_meals e save_saved_meal para pratos.' };
      const foods = allFoods(state);
      return { recipes: (Object.values(state.recipes ?? {}) as Json[]).filter((r) => !r.archived).map((r) => recipeOut(r, foods)) };
    },
  },
  {
    name: 'save_recipe',
    title: 'Criar ou editar receita',
    description:
      'Cria uma receita em lote (ou edita, com recipe_id: o que não for informado continua) no app Android, web e desktop: ingredientes CRUS com gramas (food_id de search_foods), servings = em quantas porções/marmitas foi dividida e cooked_weight_g = peso total depois de pronto (sem a panela). O app calcula os nutrientes por 100 g prontos (soma crua ÷ peso pronto), e a receita vira um alimento para o diário: registre com log_foods em gramas prontos ou servings. Sem peso pronto, o app usa a soma crua. Dá para informar ou corrigir o peso pronto depois (ex.: assou em várias fornadas). No iPhone use save_saved_meal com cooked_weight_g e servings. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        recipe_id: { type: 'string' },
        name: { type: 'string', minLength: 1, maxLength: 80 },
        ingredients: {
          type: 'array',
          minItems: 1,
          maxItems: 40,
          items: { type: 'object', properties: { food_id: { type: 'string' }, grams: { type: 'number', exclusiveMinimum: 0, maximum: 20000 } }, required: ['food_id', 'grams'], additionalProperties: false },
        },
        servings: { type: 'integer', minimum: 1, maximum: 50, description: 'Em quantas porções/marmitas foi dividida' },
        cooked_weight_g: { type: 'number', minimum: 0, maximum: 50000, description: 'Peso total depois de pronto, sem a panela; 0 apaga (volta à soma crua)' },
        portions: { type: 'integer', minimum: 1, maximum: 50, description: 'Nome antigo de servings' },
        cooked_weight_grams: { type: 'number', minimum: 0, maximum: 50000, description: 'Nome antigo de cooked_weight_g' },
      },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      if (isSwiftState(state)) throw new ToolError('O app de iPhone não tem receitas. Salve como prato com save_saved_meal (ingredientes e gramas).');
      const foods = allFoods(state);
      for (const i of (args.ingredients ?? []) as Json[]) if (!foods[i.food_id] || String(i.food_id).startsWith('recipe-')) throw new ToolError(`Ingrediente ${i.food_id} não existe (receitas não entram como ingrediente).`);
      const existing = args.recipe_id ? state.recipes?.[args.recipe_id] : undefined;
      if (args.recipe_id && !existing) throw new ToolError('Receita não encontrada. Use list_recipes.');
      if (!existing && (!args.name || !args.ingredients)) throw new ToolError('Receita nova precisa de name e ingredients.');
      const servings = args.servings ?? args.portions ?? existing?.portions ?? 1;
      const cookedArg = args.cooked_weight_g ?? args.cooked_weight_grams;
      const cooked = cookedArg !== undefined ? (cookedArg > 0 ? r0(cookedArg) : undefined) : existing?.cookedWeightGrams;
      const recipe = {
        id: existing?.id ?? ctx.newId(),
        name: args.name !== undefined ? String(args.name).trim() : existing.name,
        ingredients: args.ingredients ? (args.ingredients as Json[]).map((i) => ({ foodId: i.food_id, grams: r1(i.grams) })) : existing.ingredients,
        portions: servings,
        ...(cooked ? { cookedWeightGrams: cooked } : {}),
        createdAt: existing?.createdAt ?? ctx.nowIso,
      };
      state.recipes = { ...(state.recipes ?? {}), [recipe.id]: recipe };
      return { saved: recipeOut(recipe, allFoods(state)), created: !existing };
    },
  },
  {
    name: 'delete_recipe',
    title: 'Apagar receita',
    description: 'Apaga uma receita. Se ela já foi usada no diário ou num prato, fica arquivada para o histórico continuar certo. Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { recipe_id: { type: 'string' } }, required: ['recipe_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const r = state.recipes?.[args.recipe_id];
      if (!r) throw new ToolError('Receita não encontrada. Use list_recipes.');
      const foodId = `recipe-${r.id}`;
      const inUse = foodInUse(state, foodId);
      const recipes = { ...state.recipes };
      if (inUse) recipes[r.id] = { ...r, archived: true };
      else delete recipes[r.id];
      state.recipes = recipes;
      state.favorites = (state.favorites ?? []).filter((f: string) => f !== foodId);
      return { deleted: r.name, archived: inUse };
    },
  },
  {
    name: 'create_food',
    title: 'Cadastrar alimento',
    description:
      'Cadastra um alimento novo (ex.: de um rótulo) sem registrar no diário. Valores por 100 g: kcal e macros obrigatórios; também aceita fibra, açúcares totais (sugars) e adicionados (addedSugars), gorduras saturadas/trans, sódio (mg) e os micronutrientes do rótulo com as chaves do app (calcium, iron, magnesium, potassium, zinc, vitaminA, vitaminC, vitaminD, vitaminB12, phosphorus…, cada uma na unidade indicada). Eles entram nos totais e no resumo do dia. Avisa quando as kcal não batem com os macros. Confira antes com search_foods se ele já existe.',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string', minLength: 2, maxLength: 120 },
        brand: { type: 'string', maxLength: 80 },
        barcode: { type: 'string', maxLength: 20 },
        per100g: PER100G,
        serving_grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000 },
        serving_description: { type: 'string', maxLength: 60 },
      },
      required: ['name', 'per100g'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const p = args.per100g ?? {};
      for (const k of ['kcal', 'protein', 'carbs', 'fat']) if (typeof p[k] !== 'number') throw new ToolError('per100g precisa de kcal, protein, carbs e fat.');
      const food = {
        id: ctx.newId(),
        name: String(args.name).trim(),
        ...(args.brand ? { brand: String(args.brand).trim() } : {}),
        ...(args.barcode ? { barcode: String(args.barcode).trim() } : {}),
        source: 'manual',
        kind: 'food',
        per100g: cleanNutrients(p),
        ...(args.serving_grams ? { servingGrams: args.serving_grams } : {}),
        ...(args.serving_description ? { servingDescription: String(args.serving_description).trim() } : {}),
        createdAt: ctx.nowIso,
      };
      state.customFoods = { ...(state.customFoods ?? {}), [food.id]: food };
      return { created: { id: food.id, name: food.name, per100g: food.per100g }, check: macroKcalCheck(food.per100g) };
    },
  },
  {
    name: 'delete_food',
    title: 'Apagar alimento cadastrado',
    description: 'Apaga um alimento cadastrado pelo usuário. Se ele já foi usado no diário, num prato ou numa receita, fica arquivado (some da busca, mas o histórico continua certo). Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { food_id: { type: 'string' } }, required: ['food_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const f = state.customFoods?.[args.food_id];
      if (!f) throw new ToolError('Só dá para apagar alimentos cadastrados pelo usuário. Use search_foods (editable=true).');
      const inUse = foodInUse(state, f.id);
      const custom = { ...state.customFoods };
      if (inUse) custom[f.id] = { ...f, archived: true };
      else delete custom[f.id];
      state.customFoods = custom;
      state.favorites = (state.favorites ?? []).filter((x: string) => x !== f.id);
      return { deleted: f.name, archived: inUse };
    },
  },
  {
    name: 'get_food_preparations',
    title: 'Peso cru × pronto de um alimento',
    description:
      'Preparos em que dá para pesar o alimento (raw = cru, boiled = cozido em água, roasted = airfryer/assado, grilled = grelhado/refogado), com o fator de rendimento (pronto ÷ cru), se foi medido pelo usuário e quantos gramas de referência valem 100 g pesados nesse preparo. A conversão parte do estado em que o alimento foi cadastrado (ex.: "Batata, doce, cozida" ou "patinho grelhado"). Use antes de log_foods com preparation.',
    inputSchema: { type: 'object', properties: { food_id: { type: 'string' } }, required: ['food_id'], additionalProperties: false },
    readOnly: true,
    run: (state, args) => {
      const food = allFoods(state)[args.food_id];
      if (!food) throw new ToolError('Alimento não encontrado. Use search_foods.');
      const list = preparationsOut(state, food);
      return {
        food_id: food.id,
        food: food.name,
        registered_as: D.PREP_LABEL[D.basePreparation(food)],
        preparations: list,
        note: list.length
          ? 'O fator só converte água; óleo e tempero entram numa receita em lote (save_recipe / save_saved_meal).'
          : 'Sem preparo padrão para este alimento. Meça o rendimento com set_cooking_factor (pesou cru e pronto).',
      };
    },
  },
  {
    name: 'set_cooking_factor',
    title: 'Salvar rendimento medido (cru × pronto)',
    description:
      'Guarda o rendimento que o usuário mediu para um alimento num preparo: informe factor (pronto ÷ cru, ex.: 0,70) ou raw_grams e cooked_grams (pesou cru e pronto). Vale mais que o padrão e aparece no app como medida "g pronto – …". reset = true volta ao padrão. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        food_id: { type: 'string' },
        preparation: { type: 'string', enum: ['boiled', 'roasted', 'grilled'] },
        factor: { type: 'number', minimum: 0.2, maximum: 5 },
        raw_grams: { type: 'number', exclusiveMinimum: 0, maximum: 50000 },
        cooked_grams: { type: 'number', exclusiveMinimum: 0, maximum: 50000 },
        reset: { type: 'boolean' },
      },
      required: ['food_id', 'preparation'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args) => {
      const food = allFoods(state)[args.food_id];
      if (!food) throw new ToolError('Alimento não encontrado. Use search_foods.');
      if (food.kind === 'recipe' || food.source === 'recipe') throw new ToolError('Receita não tem fator: o peso pronto dela fica na própria receita (save_recipe).');
      if (!['boiled', 'roasted', 'grilled'].includes(args.preparation)) throw new ToolError('preparation deve ser boiled, roasted ou grilled.');
      const all = { ...(state.cookingFactors ?? {}) };
      const own = { ...(all[food.id] ?? {}) };
      let factor: number | undefined;
      if (args.reset) {
        delete own[args.preparation];
      } else {
        factor = args.factor ?? (args.raw_grams && args.cooked_grams ? D.measuredFactor(args.raw_grams, args.cooked_grams) : undefined);
        if (!factor) throw new ToolError('Informe factor, ou raw_grams e cooked_grams, ou reset.');
        if (factor < 0.2 || factor > 5) throw new ToolError('Fator fora do esperado (entre 0,2 e 5). Confira os pesos.');
        own[args.preparation] = Math.round(factor * 1000) / 1000;
      }
      if (Object.keys(own).length) all[food.id] = own;
      else delete all[food.id];
      state.cookingFactors = all;
      return { food: food.name, preparation: args.preparation, factor: own[args.preparation] ?? null, preparations: preparationsOut(state, food) };
    },
  },
  {
    name: 'set_favorite',
    title: 'Favoritar alimento',
    description: 'Marca ou desmarca um alimento como favorito (aparece primeiro na busca do app).',
    inputSchema: { type: 'object', properties: { food_id: { type: 'string' }, favorite: { type: 'boolean' } }, required: ['food_id', 'favorite'], additionalProperties: false },
    readOnly: false,
    run: (state, args) => {
      const f = allFoods(state)[args.food_id];
      if (!f) throw new ToolError('Alimento não encontrado. Use search_foods.');
      const set = new Set<string>(state.favorites ?? []);
      if (args.favorite) set.add(f.id);
      else set.delete(f.id);
      state.favorites = [...set].sort();
      return { food: f.name, favorite: Boolean(args.favorite), favorites: state.favorites.length };
    },
  },
  {
    name: 'get_favorites',
    title: 'Alimentos favoritos',
    description: 'Alimentos marcados como favoritos, com valores por 100 g.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: true,
    run: (state) => {
      const foods = allFoods(state);
      return { favorites: ((state.favorites ?? []) as string[]).filter((id) => foods[id]).map((id) => ({ id, name: foods[id].name, per100g: macros(foods[id].per100g) })) };
    },
  },
  // ----- diário -----
  {
    name: 'update_diary_entry',
    title: 'Corrigir lançamento do diário',
    description: 'Muda as gramas, a refeição ou a data de um lançamento do diário (entry_id de get_diary). Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: { entry_id: { type: 'string' }, grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000 }, meal: { type: 'string', enum: MEAL_KEYS }, date: DATE, food_id: { type: 'string', description: 'Troca o alimento' } },
      required: ['entry_id'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const entries = [...(state.entries ?? [])] as Json[];
      const i = entries.findIndex((e) => e.id === args.entry_id);
      if (i < 0) throw new ToolError('Lançamento não encontrado. Use get_diary.');
      const foods = allFoods(state);
      const e = { ...entries[i] };
      const before = { date: e.date, meal: e.meal, food: foods[e.foodId]?.name, grams: e.grams };
      if (args.date !== undefined) {
        if (!isDate(args.date)) throw new ToolError('Data inválida.');
        e.date = args.date;
      }
      if (args.meal !== undefined) e.meal = args.meal;
      if (args.food_id !== undefined) {
        if (!foods[args.food_id]) throw new ToolError('Alimento não encontrado.');
        e.foodId = args.food_id;
        delete e.portion;
        delete e.quantity;
      }
      if (args.grams !== undefined) {
        // A medida caseira (ex.: "2 unidades") acompanha a mudança de gramas.
        if (typeof e.quantity === 'number' && e.grams > 0) e.quantity = Math.round((e.quantity * args.grams) / e.grams * 100) / 100;
        e.grams = r1(args.grams);
      }
      entries[i] = e;
      state.entries = entries;
      return { before, after: { date: e.date, meal: e.meal, food: foods[e.foodId]?.name, grams: e.grams, ...macros(D.scaleNutrients(foods[e.foodId].per100g, e.grams)) }, day_totals: macros(D.dayTotals(entriesByDate(state)[e.date], foods)), day_target: dayTargetFor(state, ctx, e.date) };
    },
  },
  {
    name: 'copy_meal',
    title: 'Copiar refeição',
    description: 'Copia todos os alimentos de uma refeição de um dia para outro (ex.: repetir o almoço de ontem). Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: { from_date: DATE, to_date: DATE, meal: { type: 'string', enum: MEAL_KEYS }, to_meal: { type: 'string', enum: MEAL_KEYS } },
      required: ['from_date', 'meal'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const to = args.to_date ?? ctx.today;
      if (!isDate(args.from_date) || !isDate(to)) throw new ToolError('Datas inválidas.');
      const src = ((state.entries ?? []) as Json[]).filter((e) => e.date === args.from_date && e.meal === args.meal);
      if (!src.length) throw new ToolError('Essa refeição está vazia nesse dia.');
      const copies = src.map((e) => ({ ...e, id: ctx.newId(), date: to, meal: args.to_meal ?? args.meal }));
      state.entries = [...state.entries, ...copies];
      const foods = allFoods(state);
      return { copied: copies.length, day_totals: macros(D.dayTotals(entriesByDate(state)[to], foods)), day_target: dayTargetFor(state, ctx, to) };
    },
  },
  {
    name: 'delete_weight',
    title: 'Apagar pesagem',
    description: 'Apaga a pesagem de um dia. Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { date: DATE }, required: ['date'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args, ctx) => {
      const before = (state.weights ?? []).length;
      state.weights = ((state.weights ?? []) as Json[]).filter((w) => w.date !== args.date);
      if (state.weights.length === before) throw new ToolError('Não há pesagem nesse dia.');
      applyTrendToProfile(state);
      return { deleted: args.date, targets: targetsFor(state, ctx)?.targets };
    },
  },
  {
    name: 'log_steps',
    title: 'Registrar passos',
    description: 'Registra o total de passos de um dia (substitui o valor do dia). Só no app de iPhone.',
    inputSchema: { type: 'object', properties: { date: DATE, steps: { type: 'integer', minimum: 0, maximum: 200000 } }, required: ['steps'], additionalProperties: false },
    readOnly: false,
    run: (state, args, ctx) => {
      if (!isSwiftState(state)) throw new ToolError('O registro de passos existe só no app de iPhone.');
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida.');
      state.stepsLog = { ...(state.stepsLog ?? {}), [date]: Math.round(args.steps) };
      return { saved: { date, steps: Math.round(args.steps) } };
    },
  },
  {
    name: 'set_training_day',
    title: 'Marcar dia de treino',
    description: 'Marca ou desmarca um dia como dia de treino. Com ciclo de carboidrato ligado, isso muda as kcal e o carboidrato do dia.',
    inputSchema: { type: 'object', properties: { date: DATE, training: { type: 'boolean' } }, required: ['training'], additionalProperties: false },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida.');
      if (Array.isArray(state.trainingDays) || isSwiftState(state)) {
        const set = new Set<string>(Array.isArray(state.trainingDays) ? state.trainingDays : []);
        if (args.training) set.add(date);
        else set.delete(date);
        state.trainingDays = [...set].sort();
      } else {
        state.trainingDays = { ...(state.trainingDays ?? {}), [date]: Boolean(args.training) };
      }
      return { date, training: Boolean(args.training), day_target: dayTargetFor(state, ctx, date) };
    },
  },
  {
    name: 'get_water',
    title: 'Água',
    description:
      'Água por dia (ml) e a meta do app: 35 ml por kg, mínimo de 2,0 L para homens e 1,6 L para mulheres (EFSA), +500 ml em dia de treino (ACSM). ml = logged_ml (botões de água) + drinks_ml (bebidas do diário pelo teor de água: refrigerante ≈ 89%, zero ≈ 99%, café e chá ≈ 99%, suco ≈ 88%, leite ≈ 88–90%; álcool não conta). Padrão: últimos 7 dias.',
    inputSchema: { type: 'object', properties: { start_date: DATE, end_date: DATE }, additionalProperties: false },
    readOnly: true,
    run: (state, args, ctx) => {
      const [start, end] = range(args, ctx, 7);
      const days = [];
      const foods = allFoods(state);
      for (let d = start; d <= end; d = addDays(d, 1)) days.push(waterDay(state, ctx, d, foods));
      const logged = days.filter((d) => d.ml > 0);
      return { days, average_ml_logged_days: logged.length ? r0(logged.reduce((s, d) => s + d.ml, 0) / logged.length) : undefined };
    },
  },
  {
    name: 'log_water',
    title: 'Registrar água',
    description:
      'Soma ml de água ao dia (ex.: 473 de uma garrafa). Para corrigir, use set_total_ml com o total do dia (0 zera). Só no app de iPhone.',
    inputSchema: {
      type: 'object',
      properties: { date: DATE, ml: { type: 'integer', minimum: -5000, maximum: 5000, description: 'Quanto somar (negativo desconta)' }, set_total_ml: { type: 'integer', minimum: 0, maximum: 15000 } },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      if (!isSwiftState(state)) throw new ToolError('O registro de água existe só no app de iPhone.');
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida.');
      if (args.ml === undefined && args.set_total_ml === undefined) throw new ToolError('Informe ml ou set_total_ml.');
      const current = state.waterLog?.[date] ?? 0;
      const total = Math.max(0, Math.round(args.set_total_ml ?? current + args.ml));
      const log = { ...(state.waterLog ?? {}) };
      if (total > 0) log[date] = total;
      else delete log[date];
      state.waterLog = log;
      return { before_ml: current, ...waterDay(state, ctx, date) }; // before_ml e set_total_ml contam só a água registrada
    },
  },
  // ----- perfil e configurações -----
  {
    name: 'update_profile',
    title: 'Editar perfil',
    description:
      'Edita dados do perfil que não são do objetivo: nome, sexo, data de nascimento, altura, % de gordura, peso alvo (goal_weight_kg; null remove), ritmo semanal em % do peso (weekly_rate_pct, sem sinal: o objetivo define se é ganho ou perda), programa de macros (balanced, lowFat, lowCarb) e dia do check-in semanal (0 = domingo). Para objetivo, proteína, atividade e afins use update_goals. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string', maxLength: 60 },
        sex: { type: 'string', enum: ['male', 'female'] },
        birth_date: DATE,
        height_cm: { type: 'number', minimum: 100, maximum: 250 },
        body_fat_pct: { type: ['number', 'null'], minimum: 3, maximum: 60 },
        goal_weight_kg: { type: ['number', 'null'], minimum: 30, maximum: 300 },
        weekly_rate_pct: { type: ['number', 'null'], minimum: 0, maximum: 1.5 },
        macro_program: { type: 'string', enum: ['balanced', 'lowFat', 'lowCarb'] },
        check_in_weekday: { type: 'integer', minimum: 0, maximum: 6 },
      },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      requireProfile(state);
      const before = targetsFor(state, ctx)?.targets;
      const old = state.profile;
      const p = { ...old };
      const optional = (key: string, value: unknown, round: (n: number) => number) => {
        if (value === undefined) return;
        if (value === null) delete p[key];
        else p[key] = round(value as number);
      };
      if (args.name !== undefined) p.name = String(args.name).trim();
      if (args.sex) p.sex = args.sex;
      if (args.birth_date) {
        if (!isDate(args.birth_date)) throw new ToolError('Data de nascimento inválida.');
        // O iPhone guarda a data completa (ISO); o Expo, só AAAA-MM-DD.
        p.birthDate = typeof old.birthDate === 'string' && old.birthDate.length > 10 ? `${args.birth_date}${old.birthDate.slice(10)}` : args.birth_date;
      }
      if (args.height_cm !== undefined) p.heightCm = r1(args.height_cm);
      optional('bodyFatPct', args.body_fat_pct, (n) => r1(n)!);
      optional('goalWeightKg', args.goal_weight_kg, (n) => r1(n)!);
      optional('weeklyRatePct', args.weekly_rate_pct, (n) => Math.round(n * 100) / 100);
      if (args.macro_program) p.macroProgram = args.macro_program;
      if (args.check_in_weekday !== undefined) p.checkInWeekday = args.check_in_weekday;
      state.profile = p;
      recordGoalPeriod(state, old, ctx);
      const after = targetsFor(state, ctx);
      return { profile: normalizedProfile(state), targets_before: before, targets_after: after?.targets };
    },
  },
  {
    name: 'get_protein_gap',
    title: 'Proteína que falta no dia',
    description:
      'Quanto falta de proteína no dia (padrão: hoje) para bater a meta e a dose de whey sugerida para repor, como o aviso do fim do dia no Diário: whey escolhido nas configurações, medidas práticas (meia dose = 15 g, 1 dose = 30 g, no máximo 2 doses e ~40 g de proteína), impacto em proteína e calorias e se passa da meta de calorias. O whey é reserva: não entra nas refeições salvas. Também diz se já passou do horário da checagem e se o usuário tocou "Hoje não".',
    inputSchema: { type: 'object', properties: { date: DATE }, additionalProperties: false },
    readOnly: true,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      const { r, whey, cfg, eaten, target, list } = proteinGap(state, ctx, date);
      const dose = D.hasDose(r)
        ? {
            grams: r.grams,
            measure: r.label,
            protein_g: r.protein,
            kcal: r.kcal,
            day_kcal_after: r.kcalAfter,
            target_kcal: target.kcal,
            over_kcal_target: r.overKcal,
            protein_still_missing_g: r.remainingGap,
            meal: D.TOP_UP_MEAL,
          }
        : undefined;
      return {
        date,
        protein_eaten_g: r1(eaten.protein ?? 0),
        protein_target_g: target.protein,
        protein_gap_g: r.gap,
        kcal_eaten: r0(eaten.kcal ?? 0),
        kcal_target: target.kcal,
        status: r.status,
        message: TOP_UP_STATUS[r.status],
        suggestion: dose,
        whey: wheyOut(whey),
        settings: { enabled: cfg.enabled, check_time: cfg.checkTime, min_gap_g: cfg.minGapG, food_id: cfg.foodId ?? null },
        dismissed: cfg.dismissed.includes(date),
        check_due: date === ctx.today ? D.topUpDue(state.proteinTopUp, date, ctx.today, localMinutes(ctx), list) : undefined,
      };
    },
  },
  {
    name: 'log_protein_top_up',
    title: 'Registrar dose de whey',
    description:
      'Equivale ao botão "Registrar dose" do aviso de proteína: lança o whey escolhido nas configurações no diário, na ceia, com os gramas sugeridos por get_protein_gap (ou os grams informados). Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: { date: DATE, grams: { type: 'number', exclusiveMinimum: 0, maximum: 120, description: 'Gramas de pó (padrão: a dose sugerida)' } },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      const { r, whey } = proteinGap(state, ctx, date);
      if (!whey) throw new ToolError(TOP_UP_STATUS.no_whey);
      let grams = args.grams;
      if (grams === undefined) {
        if (!D.hasDose(r)) throw new ToolError(`${TOP_UP_STATUS[r.status]} Para registrar mesmo assim, informe grams.`);
        grams = r.grams;
      }
      if (!(grams > 0 && grams <= 120)) throw new ToolError('Gramas devem estar entre 0 e 120.');
      const note = D.hasDose(r) && r.grams === grams ? r.label : `${grams} g`;
      const entry = { id: ctx.newId(), date, meal: D.TOP_UP_MEAL, foodId: whey.id, grams, note };
      state.entries = [...(state.entries ?? []), entry];
      const foods = allFoods(state);
      return {
        added: { entry_id: entry.id, food: whey.name, grams, meal: D.TOP_UP_MEAL, ...macros(D.scaleNutrients(whey.per100g, grams)) },
        day_totals: macros(D.dayTotals(entriesByDate(state)[date], foods)),
        day_target: dayTargetFor(state, ctx, date),
      };
    },
  },
  {
    name: 'skip_protein_top_up',
    title: 'Hoje não (whey)',
    description: 'Equivale ao botão "Hoje não": esconde o aviso de whey do dia no app (padrão: hoje).',
    inputSchema: { type: 'object', properties: { date: DATE }, additionalProperties: false },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida (AAAA-MM-DD).');
      state.proteinTopUp = D.dismissTopUp(state.proteinTopUp, date);
      return { date, dismissed: true };
    },
  },
  {
    name: 'update_settings',
    title: 'Configurações',
    description:
      'Muda configurações do app. auto_weight_from_log: o peso do perfil (e as metas) acompanha o peso de tendência. dynamic_expenditure (só iPhone): o gasto aprende com o diário e o peso; desligado usa só a fórmula. Android, web e desktop também aceitam theme_id e color_mode (light, dark, system). protein_top_up (os dois apps): o whey de reserva do fim do dia — enabled (ligar/desligar a sugestão), check_time (HH:MM, padrão 20:00), food_id (qual whey; veja get_protein_gap e search_foods) e min_gap_g (só sugere se faltar mais que isso, padrão 10). sodium_limit_mg (os dois apps): limite diário de sódio em mg, inteiro de 1000 a 5000 (padrão 2000, OMS/ANVISA; o app oferece 1500, 2000 e 2300).',
    inputSchema: {
      type: 'object',
      properties: {
        auto_weight_from_log: { type: 'boolean' },
        dynamic_expenditure: { type: 'boolean' },
        theme_id: { type: 'string', maxLength: 30 },
        color_mode: { type: 'string', enum: ['light', 'dark', 'system'] },
        sodium_limit_mg: { type: 'integer', minimum: 1000, maximum: 5000, description: 'Limite diário de sódio (mg)' },
        protein_top_up: {
          type: 'object',
          properties: {
            enabled: { type: 'boolean' },
            check_time: { type: 'string', pattern: '^([01]\\d|2[0-3]):[0-5]\\d$', description: 'Horário da checagem, HH:MM' },
            food_id: { type: 'string', maxLength: 80, description: 'Whey usado na sugestão' },
            min_gap_g: { type: 'number', minimum: 0, maximum: 100 },
          },
          additionalProperties: false,
        },
      },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args) => {
      const swift = isSwiftState(state);
      if (args.protein_top_up) {
        const t = args.protein_top_up;
        const next: Json = { ...(state.proteinTopUp ?? {}) };
        if (t.enabled !== undefined) next.enabled = Boolean(t.enabled);
        if (t.check_time !== undefined) {
          if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(String(t.check_time))) throw new ToolError('check_time deve ser HH:MM (ex.: 20:00).');
          next.checkTime = String(t.check_time);
        }
        if (t.min_gap_g !== undefined) {
          if (!(t.min_gap_g >= 0 && t.min_gap_g <= 100)) throw new ToolError('min_gap_g deve estar entre 0 e 100.');
          next.minGapG = Number(t.min_gap_g);
        }
        if (t.food_id !== undefined) {
          const f = allFoods(state)[t.food_id];
          if (!f) throw new ToolError(`Alimento ${t.food_id} não existe na conta. Use search_foods (um item da base entra com log_foods ou create_food).`);
          if (!((f.per100g?.protein ?? 0) > 0)) throw new ToolError(`${f.name} não tem proteína cadastrada.`);
          next.foodId = f.id;
        }
        state.proteinTopUp = next;
      }
      if (args.sodium_limit_mg !== undefined) {
        const mg = Number(args.sodium_limit_mg);
        if (!Number.isInteger(mg) || mg < D.SODIUM_LIMIT_MIN || mg > D.SODIUM_LIMIT_MAX) {
          throw new ToolError(`sodium_limit_mg deve ser um número inteiro entre ${D.SODIUM_LIMIT_MIN} e ${D.SODIUM_LIMIT_MAX}.`);
        }
        state.sodiumLimitMg = mg;
      }
      if (args.auto_weight_from_log !== undefined) {
        state.autoWeightFromLog = Boolean(args.auto_weight_from_log);
        if (state.autoWeightFromLog) applyTrendToProfile(state);
      }
      if (args.dynamic_expenditure !== undefined) {
        if (!swift) throw new ToolError('O gasto dinâmico configurável existe só no app de iPhone.');
        state.expenditureDynamic = Boolean(args.dynamic_expenditure);
      }
      if (args.theme_id !== undefined || args.color_mode !== undefined) {
        if (swift) throw new ToolError('No iPhone o visual segue o sistema; tema e modo escuro não são configuráveis por aqui.');
        state.settings = { ...(state.settings ?? {}), ...(args.theme_id ? { themeId: args.theme_id } : {}), ...(args.color_mode ? { colorMode: args.color_mode } : {}) };
      }
      const top = D.topUpSettings(state.proteinTopUp);
      return {
        auto_weight_from_log: state.autoWeightFromLog !== false,
        sodium_limit_mg: D.sodiumLimit(state.sodiumLimitMg),
        protein_top_up: { enabled: top.enabled, check_time: top.checkTime, food_id: top.foodId ?? null, min_gap_g: top.minGapG },
        ...(swift ? { dynamic_expenditure: state.expenditureDynamic !== false } : { theme_id: state.settings?.themeId, color_mode: state.settings?.colorMode }),
      };
    },
  },
  // ----- corpo -----
  {
    name: 'get_body_metrics',
    title: 'Medidas, gordura e check-ins',
    description:
      'Registros de % de gordura, medidas corporais (cm), check-ins semanais do coach (peso de tendência, gasto, metas definidas), histórico de objetivos e passos por dia, no período (padrão: últimos 90 dias).',
    inputSchema: { type: 'object', properties: { start_date: DATE, end_date: DATE }, additionalProperties: false },
    readOnly: true,
    run: (state, args, ctx) => {
      const end = args.end_date ?? ctx.today;
      const start = args.start_date ?? addDays(end, -89);
      if (!isDate(start) || !isDate(end) || start > end) throw new ToolError('Datas inválidas (AAAA-MM-DD).');
      const inRange = (d: string) => d >= start && d <= end;
      const measurements = ((state.measurements ?? []) as Json[]).filter((m) => inRange(m.date));
      const bodyFat = isSwiftState(state)
        ? ((state.bodyFatLog ?? []) as Json[]).filter((b) => inRange(b.date)).map((b) => ({ date: b.date, pct: b.pct, source: b.source }))
        : measurements.filter((m) => typeof m.bodyFatPct === 'number').map((m) => ({ date: m.date, pct: m.bodyFatPct }));
      return {
        start_date: start,
        end_date: end,
        body_fat: bodyFat,
        measurements_cm: measurements.map((m) => ({ date: m.date, ...(m.cm ?? Object.fromEntries(Object.entries(m).filter(([k]) => k.endsWith('Cm')))) })),
        check_ins: ((state.checkIns ?? []) as Json[]).filter((c) => inRange(String(c.date).slice(0, 10))),
        goal_history: state.goalHistory ?? [],
        steps: Object.entries(state.stepsLog ?? {}).filter(([d]) => inRange(d)).sort(([a], [b]) => a.localeCompare(b)).map(([date, steps]) => ({ date, steps })),
      };
    },
  },
  {
    name: 'log_body_fat',
    title: 'Registrar % de gordura',
    description: 'Registra o % de gordura corporal de um dia (substitui o do dia). O coach usa no check-in semanal.',
    inputSchema: { type: 'object', properties: { date: DATE, pct: { type: 'number', minimum: 3, maximum: 60 } }, required: ['pct'], additionalProperties: false },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida.');
      const pct = r1(args.pct);
      if (isSwiftState(state)) {
        const list = ((state.bodyFatLog ?? []) as Json[]).filter((b) => b.date !== date);
        list.push({ date, pct, source: 'app' });
        state.bodyFatLog = list.sort((a, b) => a.date.localeCompare(b.date));
      } else {
        const list = [...((state.measurements ?? []) as Json[])];
        const i = list.findIndex((m) => m.date === date);
        if (i >= 0) list[i] = { ...list[i], bodyFatPct: pct };
        else list.push({ date, bodyFatPct: pct });
        state.measurements = list.sort((a, b) => a.date.localeCompare(b.date));
      }
      return { saved: { date, pct } };
    },
  },
  {
    name: 'log_measurements',
    title: 'Registrar medidas',
    description: 'Registra medidas corporais em cm num dia (junta com as que já existem no dia). Locais: ' + MEASUREMENT_SITES.join(', ') + '.',
    inputSchema: {
      type: 'object',
      properties: {
        date: DATE,
        cm: { type: 'object', properties: Object.fromEntries(MEASUREMENT_SITES.map((s) => [s, { type: 'number', minimum: 10, maximum: 250 }])), additionalProperties: false, minProperties: 1 },
      },
      required: ['cm'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida.');
      const values = Object.fromEntries(Object.entries(args.cm ?? {}).filter(([k, v]) => MEASUREMENT_SITES.includes(k) && typeof v === 'number').map(([k, v]) => [k, r1(v as number)]));
      if (!Object.keys(values).length) throw new ToolError('Informe ao menos uma medida.');
      const list = [...((state.measurements ?? []) as Json[])];
      const i = list.findIndex((m) => m.date === date);
      let saved: Json;
      if (isSwiftState(state)) {
        saved = { date, cm: { ...(i >= 0 ? list[i].cm : {}), ...values } };
      } else {
        const flat: Json = {};
        for (const [k, v] of Object.entries(values)) {
          const key = EXPO_SITE[k];
          if (!key) throw new ToolError(`O app Android/web não tem a medida ${k}.`);
          flat[key] = v;
        }
        saved = { ...(i >= 0 ? list[i] : { date }), ...flat };
      }
      if (i >= 0) list[i] = saved;
      else list.push(saved);
      state.measurements = list.sort((a, b) => a.date.localeCompare(b.date));
      return { saved };
    },
  },
  // ----- suplementos -----
  {
    name: 'save_supplement',
    title: 'Criar ou editar suplemento',
    description:
      'Adiciona ao protocolo um suplemento, vitamina ou remédio (ou edita, com supplement_id): dose, unidade, doses por dia, horários ("08:00") e dias da semana (0 = domingo; vazio = todo dia). Para remédios o app só registra: nunca sugira dose. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        supplement_id: { type: 'string' },
        name: { type: 'string', minLength: 1, maxLength: 60 },
        kind: { type: 'string', enum: ['suplemento', 'vitamina', 'medicamento'] },
        dose: { type: 'number', exclusiveMinimum: 0, maximum: 100000 },
        unit: { type: 'string', enum: ['g', 'mg', 'mcg', 'UI', 'cápsula', 'comprimido', 'gota', 'ml'] },
        times_per_day: { type: 'integer', minimum: 1, maximum: 10 },
        times: { type: 'array', items: { type: 'string', pattern: '^\\d{2}:\\d{2}$' }, maxItems: 10 },
        weekdays: { type: 'array', items: { type: 'integer', minimum: 0, maximum: 6 }, maxItems: 7 },
        note: { type: 'string', maxLength: 200 },
        nutrients: {
          type: 'object',
          description: 'Vitaminas e minerais por dose, na unidade do app (ex.: vitaminD em µg, epaDha em g). Somam ao painel de micros. Objeto vazio apaga.',
          properties: Object.fromEntries(
            (D.NUTRIENTS as Json[])
              .filter((n) => n.group === 'micro' || ['omega3', 'epaDha', 'omega6'].includes(n.key))
              .map((n) => [n.key, { type: 'number', minimum: 0, description: `${n.label} (${n.unit})` }]),
          ),
          additionalProperties: false,
        },
      },
      required: ['name', 'kind', 'dose', 'unit'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const existing = args.supplement_id ? state.supplements?.[args.supplement_id] : undefined;
      if (args.supplement_id && !existing) throw new ToolError('Suplemento não encontrado. Use get_supplements.');
      const sup = {
        ...(existing ?? {}),
        id: existing?.id ?? ctx.newId(),
        name: String(args.name).trim(),
        kind: args.kind,
        dose: args.dose,
        unit: args.unit,
        timesPerDay: args.times_per_day ?? existing?.timesPerDay ?? 1,
        ...(args.times ? { times: args.times } : {}),
        ...(args.weekdays ? { weekdays: [...new Set(args.weekdays as number[])].sort() } : {}),
        ...(args.note !== undefined ? { note: String(args.note).trim() } : {}),
        createdAt: existing?.createdAt ?? ctx.nowIso,
      };
      delete (sup as Json).archived;
      if (args.nutrients !== undefined) {
        const n = cleanNutrients(args.nutrients);
        if (Object.keys(n).length) (sup as Json).nutrients = n;
        else delete (sup as Json).nutrients;
      }
      state.supplements = { ...(state.supplements ?? {}), [sup.id]: sup };
      return { saved: sup, created: !existing };
    },
  },
  {
    name: 'delete_supplement',
    title: 'Tirar suplemento do protocolo',
    description: 'Tira um item do protocolo. Se já houve doses marcadas, ele fica arquivado para o histórico. Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { supplement_id: { type: 'string' } }, required: ['supplement_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const s = state.supplements?.[args.supplement_id];
      if (!s) throw new ToolError('Suplemento não encontrado. Use get_supplements.');
      const used = Object.values(state.supplementLog ?? {}).some((day: Json) => (day?.[s.id] ?? 0) > 0);
      const all = { ...state.supplements };
      if (used) all[s.id] = { ...s, archived: true };
      else delete all[s.id];
      state.supplements = all;
      return { removed: s.name, archived: used };
    },
  },
  {
    name: 'log_supplement',
    title: 'Marcar dose tomada',
    description: 'Marca quantas doses de um item do protocolo foram tomadas num dia (0 desmarca).',
    inputSchema: { type: 'object', properties: { supplement_id: { type: 'string' }, date: DATE, doses: { type: 'integer', minimum: 0, maximum: 10 } }, required: ['supplement_id', 'doses'], additionalProperties: false },
    readOnly: false,
    run: (state, args, ctx) => {
      const s = state.supplements?.[args.supplement_id];
      if (!s) throw new ToolError('Suplemento não encontrado. Use get_supplements.');
      const date = args.date ?? ctx.today;
      if (!isDate(date)) throw new ToolError('Data inválida.');
      const day = { ...(state.supplementLog?.[date] ?? {}) };
      if (args.doses > 0) day[s.id] = args.doses;
      else delete day[s.id];
      state.supplementLog = { ...(state.supplementLog ?? {}), [date]: day };
      return { date, supplement: s.name, doses: args.doses, of: s.timesPerDay };
    },
  },
  // ----- treino -----
  {
    name: 'log_workout',
    title: 'Registrar treino feito',
    description:
      'Registra um treino já concluído (ex.: feito sem o celular): nome, início, duração e exercícios com séries (kg, reps, tipo, RPE, segundos, km). Use ids de search_exercises. Confirme com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        name: { type: 'string', minLength: 1, maxLength: 60 },
        started_at: { type: 'string', description: 'Início em ISO 8601 com fuso (ex.: 2026-12-19T18:30:00-03:00). Padrão: agora menos a duração.' },
        duration_min: { type: 'integer', minimum: 1, maximum: 600, default: 60 },
        routine_id: { type: 'string' },
        notes: { type: 'string', maxLength: 500 },
        exercises: {
          type: 'array',
          minItems: 1,
          maxItems: 30,
          items: {
            type: 'object',
            properties: {
              exercise_id: { type: 'string' },
              rest_sec: { type: 'integer', minimum: 0, maximum: 600, default: 90 },
              notes: { type: 'string', maxLength: 200 },
              sets: {
                type: 'array',
                minItems: 1,
                maxItems: 20,
                items: {
                  type: 'object',
                  properties: {
                    kg: { type: 'number', minimum: 0, maximum: 1000 },
                    reps: { type: 'integer', minimum: 0, maximum: 1000 },
                    type: { type: 'string', enum: ['warmup', 'normal', 'failure', 'drop'], default: 'normal' },
                    rpe: { type: 'number', minimum: 6, maximum: 10 },
                    seconds: { type: 'integer', minimum: 0, maximum: 86400 },
                    km: { type: 'number', minimum: 0, maximum: 500 },
                  },
                  additionalProperties: false,
                },
              },
            },
            required: ['exercise_id', 'sets'],
            additionalProperties: false,
          },
        },
      },
      required: ['name', 'exercises'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const ex = exerciseMap(state);
      const duration = args.duration_min ?? 60;
      const end = args.started_at ? new Date(new Date(args.started_at).getTime() + duration * 60000) : new Date(ctx.nowIso);
      const start = args.started_at ? new Date(args.started_at) : new Date(end.getTime() - duration * 60000);
      if (Number.isNaN(start.getTime())) throw new ToolError('started_at inválido (use ISO 8601).');
      const iso = (d: Date) => d.toISOString().replace(/\.\d{3}Z$/, 'Z');
      const workout = {
        id: ctx.newId(),
        name: String(args.name).trim(),
        ...(args.routine_id ? { routineId: args.routine_id } : {}),
        startedAt: iso(start),
        endedAt: iso(end),
        exercises: (args.exercises as Json[]).map((e) => {
          if (!ex[e.exercise_id]) throw new ToolError(`Exercício ${e.exercise_id} não existe. Use search_exercises.`);
          return {
            exerciseId: e.exercise_id,
            restSec: e.rest_sec ?? 90,
            ...(e.notes ? { notes: String(e.notes) } : {}),
            sets: (e.sets as Json[]).map((s) => ({
              type: s.type ?? 'normal',
              ...(typeof s.kg === 'number' ? { weightKg: Math.round(s.kg * 100) / 100 } : {}),
              ...(typeof s.reps === 'number' ? { reps: Math.round(s.reps) } : {}),
              ...(typeof s.rpe === 'number' ? { rpe: Math.round(s.rpe * 2) / 2 } : {}),
              ...(typeof s.seconds === 'number' ? { durationSec: Math.round(s.seconds) } : {}),
              ...(typeof s.km === 'number' ? { distanceKm: s.km } : {}),
              done: true,
            })),
          };
        }),
        ...(args.notes ? { notes: String(args.notes) } : {}),
      };
      state.workouts = [...(state.workouts ?? []), workout].sort((a: Json, b: Json) => String(b.startedAt).localeCompare(String(a.startedAt)));
      return { saved: describeWorkout(workout, ex, true) };
    },
  },
  {
    name: 'delete_workout',
    title: 'Apagar treino',
    description: 'Apaga um treino registrado (workout_id de get_workouts). Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { workout_id: { type: 'string' } }, required: ['workout_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const w = ((state.workouts ?? []) as Json[]).find((x) => x.id === args.workout_id);
      if (!w) throw new ToolError('Treino não encontrado. Use get_workouts.');
      state.workouts = state.workouts.filter((x: Json) => x.id !== w.id);
      return { deleted: { name: w.name, date: String(w.startedAt).slice(0, 10) } };
    },
  },
  {
    name: 'delete_routine',
    title: 'Apagar rotina',
    description: 'Apaga uma rotina de treino. Os treinos já feitos com ela continuam no histórico. Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { routine_id: { type: 'string' } }, required: ['routine_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const r = state.routines?.[args.routine_id];
      if (!r) throw new ToolError('Rotina não encontrada. Use get_routines.');
      const all = { ...state.routines };
      delete all[r.id];
      state.routines = all;
      return { deleted: r.name };
    },
  },
  // ----- lista de compras -----
  {
    name: 'get_shopping_list',
    title: 'Lista de compras',
    description:
      'Lista de compras da semana: pratos escolhidos e quantas vezes cada um, itens em peso cru (o que se compra) separados por seção do mercado (proteínas, laticínios, carboidratos e grãos, verduras e legumes, frutas, despensa, outros), quais já foram comprados (checked), preço pago, preço por kg/L/un e a variação contra a última semana com preço.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: true,
    run: (state) => shoppingListOut(state),
  },
  {
    name: 'generate_shopping_list',
    title: 'Gerar lista de compras pelos pratos da semana',
    description:
      'Gera (ou atualiza) a lista de compras a partir dos pratos salvos e de quantas vezes cada um será comido na semana (use list_saved_meals para os ids). Soma tudo em peso cru: arroz cozido vira arroz cru, frango grelhado vira frango cru (fatores de rendimento do app). Itens adicionados à mão, marcados e preços já anotados continuam. Confirme os pratos e as vezes com o usuário antes.',
    inputSchema: {
      type: 'object',
      properties: {
        meals: {
          type: 'array',
          minItems: 1,
          maxItems: 40,
          items: {
            type: 'object',
            properties: { meal_id: { type: 'string' }, times: { type: 'integer', minimum: 0, maximum: 21, description: 'Vezes na semana' } },
            required: ['meal_id', 'times'],
            additionalProperties: false,
          },
        },
      },
      required: ['meals'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const meals = shoppingMeals(state);
      const ids = new Set(meals.map((m) => m.id));
      const plan = (args.meals as Json[]).map((p) => {
        if (!ids.has(p.meal_id)) throw new ToolError(`Prato ${p.meal_id} não encontrado. Use list_saved_meals.`);
        const times = Math.round(Number(p.times));
        if (!(times >= 0 && times <= 21)) throw new ToolError('times deve estar entre 0 e 21.');
        return { mealId: p.meal_id, times };
      });
      if (!plan.some((p) => p.times > 0)) throw new ToolError('Escolha pelo menos um prato com times maior que zero.');
      state.shoppingList = D.regenerateList(state.shoppingList, plan, meals, allFoods(state), ctx.today);
      return shoppingListOut(state);
    },
  },
  {
    name: 'update_shopping_list',
    title: 'Editar lista de compras',
    description:
      'Muda a lista de compras da semana: add cria itens avulsos (ex.: sal, papel-toalha; a seção é escolhida pelo nome se não vier), update marca/desmarca (checked), anota o preço pago (price_brl, valor total do item) ou corrige quantidade, unidade, nome e seção, remove tira itens e uncheck_all desmarca tudo. Use os item_id de get_shopping_list.',
    inputSchema: {
      type: 'object',
      properties: {
        add: {
          type: 'array',
          maxItems: 50,
          items: { type: 'object', properties: { ...SHOP_ITEM_FIELDS, checked: { type: 'boolean' } }, required: ['name'], additionalProperties: false },
        },
        update: {
          type: 'array',
          maxItems: 100,
          items: { type: 'object', properties: { item_id: { type: 'string' }, checked: { type: 'boolean' }, ...SHOP_ITEM_FIELDS }, required: ['item_id'], additionalProperties: false },
        },
        remove: { type: 'array', maxItems: 100, items: { type: 'string' } },
        uncheck_all: { type: 'boolean' },
      },
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const list: Json = state.shoppingList ? { ...state.shoppingList, items: { ...(state.shoppingList.items ?? {}) } } : { startDate: ctx.today, plan: [], items: {} };
      const checkUnit = (u: unknown) => {
        if (u !== undefined && !SHOP_UNITS.includes(u as string)) throw new ToolError('Unidade inválida (g, kg, un, ml ou L).');
      };
      const checkSection = (c: unknown) => {
        if (c !== undefined && !SHOP_CATS.includes(c as string)) throw new ToolError('Seção inválida.');
      };
      for (const id of (args.remove ?? []) as string[]) {
        if (!list.items[id]) throw new ToolError(`Item ${id} não está na lista. Use get_shopping_list.`);
        delete list.items[id];
      }
      for (const u of (args.update ?? []) as Json[]) {
        const it = list.items[u.item_id];
        if (!it) throw new ToolError(`Item ${u.item_id} não está na lista. Use get_shopping_list.`);
        checkUnit(u.unit);
        checkSection(u.section);
        const next: Json = { ...it };
        if (u.checked !== undefined) next.checked = Boolean(u.checked);
        if (u.name !== undefined) next.name = String(u.name).trim() || it.name;
        if (u.amount !== undefined) {
          if (!(u.amount > 0)) throw new ToolError('Quantidade deve ser maior que zero.');
          next.amount = Math.round(u.amount * 100) / 100;
        }
        if (u.unit !== undefined) next.unit = u.unit;
        if (u.section !== undefined) next.category = u.section;
        if ('price_brl' in u) {
          const p = parsePrice(u.price_brl);
          if (p === undefined) delete next.priceBrl;
          else next.priceBrl = p;
        }
        list.items[it.id] = next;
      }
      for (const a of (args.add ?? []) as Json[]) {
        checkUnit(a.unit);
        checkSection(a.section);
        const name = String(a.name ?? '').trim();
        if (!name) throw new ToolError('Item sem nome.');
        if (a.amount !== undefined && !(a.amount > 0)) throw new ToolError('Quantidade deve ser maior que zero.');
        const id = ctx.newId();
        const price = parsePrice(a.price_brl);
        list.items[id] = {
          id,
          name,
          amount: a.amount !== undefined ? Math.round(a.amount * 100) / 100 : 1,
          unit: a.unit ?? 'un',
          category: a.section ?? D.shoppingCategory(name),
          checked: Boolean(a.checked),
          manual: true,
          ...(price !== undefined ? { priceBrl: price } : {}),
        };
      }
      if (args.uncheck_all) for (const k of Object.keys(list.items)) list.items[k] = { ...list.items[k], checked: false };
      state.shoppingList = list;
      return shoppingListOut(state);
    },
  },
  {
    name: 'close_shopping_week',
    title: 'Concluir compra da semana',
    description:
      'Conclui a compra da semana: guarda a lista com os preços pagos no histórico (para comparar preços e o gasto semanal) e deixa a lista vazia com o mesmo plano de pratos, pronta para gerar a próxima. Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    readOnly: false,
    run: (state, _args, ctx) => {
      const list = state.shoppingList;
      if (!list || Object.keys(list.items ?? {}).length === 0) throw new ToolError('A lista está vazia; não há o que concluir.');
      const { week, next } = D.closeWeek(list, ctx.today, ctx.newId());
      state.shoppingHistory = [...(state.shoppingHistory ?? []), week];
      state.shoppingList = next;
      return { closed: { week_id: week.id, week_start: week.startDate, items: week.items.length, total_paid_brl: week.totalBrl } };
    },
  },
  {
    name: 'get_shopping_history',
    title: 'Histórico de preços do mercado',
    description:
      'Semanas de compra concluídas, com o total gasto e a variação contra a semana anterior, e o histórico de preço por kg/L/un de cada item (subiu ou caiu). Com item, devolve só o histórico daquele item (nome como na lista).',
    inputSchema: { type: 'object', properties: { item: { type: 'string', maxLength: 80 } }, additionalProperties: false },
    readOnly: true,
    run: (state, args) => {
      const history: Json[] = [...(state.shoppingHistory ?? [])].sort((a, b) => a.startDate.localeCompare(b.startDate));
      const weeks = history.map((w, i) => {
        const prev = history[i - 1];
        return {
          week_id: w.id,
          week_start: w.startDate,
          closed_at: w.closedAt,
          items: w.items.length,
          total_paid_brl: w.totalBrl,
          ...(prev && prev.totalBrl > 0 && w.totalBrl > 0 ? { change_pct: Math.round(((w.totalBrl - prev.totalBrl) / prev.totalBrl) * 1000) / 10 } : {}),
        };
      });
      const names = new Map<string, string>();
      for (const w of history) for (const i of w.items) if (i.priceBrl) names.set(D.shoppingKey(i.name), i.name);
      if (args.item) {
        const key = D.shoppingKey(String(args.item));
        const name = names.get(key) ?? String(args.item);
        return { item: name, prices: D.priceHistory(history, name).map((p: Json) => ({ week_start: p.date, price_brl: p.priceBrl, unit_price_brl: p.unitPrice.value, per: p.unitPrice.per })) };
      }
      const paid = weeks.filter((w) => w.total_paid_brl > 0);
      return {
        weeks,
        average_week_brl: paid.length ? Math.round((paid.reduce((s, w) => s + w.total_paid_brl, 0) / paid.length) * 100) / 100 : null,
        items: [...names.values()]
          .sort((a, b) => a.localeCompare(b, 'pt-BR'))
          .map((name) => {
            const pts = D.priceHistory(history, name);
            const last = pts[pts.length - 1];
            const prev = pts[pts.length - 2];
            return {
              item: name,
              last_unit_price_brl: last.unitPrice.value,
              per: last.unitPrice.per,
              weeks_with_price: pts.length,
              ...(prev && prev.unitPrice.per === last.unitPrice.per && prev.unitPrice.value > 0
                ? { change_pct: Math.round(((last.unitPrice.value - prev.unitPrice.value) / prev.unitPrice.value) * 1000) / 10 }
                : {}),
            };
          }),
      };
    },
  },
  {
    name: 'delete_shopping_week',
    title: 'Apagar semana do histórico de compras',
    description: 'Apaga uma semana concluída do histórico de compras (os preços dela deixam de contar). Confirme com o usuário antes.',
    inputSchema: { type: 'object', properties: { week_id: { type: 'string' } }, required: ['week_id'], additionalProperties: false },
    readOnly: false,
    destructive: true,
    run: (state, args) => {
      const w = (state.shoppingHistory ?? []).find((x: Json) => x.id === args.week_id);
      if (!w) throw new ToolError('Semana não encontrada. Use get_shopping_history.');
      state.shoppingHistory = state.shoppingHistory.filter((x: Json) => x.id !== w.id);
      return { deleted: { week_start: w.startDate, total_paid_brl: w.totalBrl } };
    },
  },
];

export const TOOL_BY_NAME = new Map(TOOLS.map((t) => [t.name, t]));

/** Lista no formato do MCP (tools/list). */
export function toolList() {
  return TOOLS.map((t) => ({
    name: t.name,
    title: t.title,
    description: t.description,
    inputSchema: t.inputSchema,
    annotations: { title: t.title, readOnlyHint: t.readOnly, destructiveHint: t.destructive ?? false, idempotentHint: t.readOnly, openWorldHint: false },
  }));
}
