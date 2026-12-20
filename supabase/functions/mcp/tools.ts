// Ferramentas do conector do Claude. Cada uma lê ou altera o estado do app (o mesmo JSON que o app
// sincroniza na tabela user_state). As contas usam a lógica do app, empacotada em domain.generated.js.
//
// O estado pode vir do app Expo (Android, web, desktop) ou do app de iPhone em Swift. Os formatos são
// quase iguais; as diferenças tratadas aqui: trainingDays (objeto no Expo, lista no Swift),
// birthDate (AAAA-MM-DD no Expo, data ISO completa no Swift) e o campo uid que o Swift exige nos
// exercícios de rotinas e treinos.

import * as Domain from './domain.generated.js';

// deno-lint-ignore no-explicit-any
export type AppState = Record<string, any>;
// deno-lint-ignore no-explicit-any
type Json = any;
// O pacote gerado é JavaScript puro; os tipos de verdade estão em src/domain.
const D: Json = Domain;

export type ToolContext = {
  /** Data de hoje no fuso do usuário (AAAA-MM-DD). */
  today: string;
  /** Hora atual em ISO, sem milissegundos (o app de iPhone não lê milissegundos). */
  nowIso: string;
  newId: () => string;
};

export class ToolError extends Error {}

type ToolDef = {
  name: string;
  title: string;
  description: string;
  inputSchema: Json;
  readOnly: boolean;
  destructive?: boolean;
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

function entriesByDate(state: AppState): Record<string, Json[]> {
  const out: Record<string, Json[]> = {};
  for (const e of (state.entries ?? []) as Json[]) (out[e.date] ??= []).push(e);
  return out;
}

/** Metas como o app calcula: gasto adaptativo quando há dados, senão a fórmula. */
function targetsFor(state: AppState, ctx: ToolContext, foods = allFoods(state)) {
  const profile = normalizedProfile(state);
  if (!profile) return undefined;
  const intakeByDate = Object.fromEntries(
    Object.entries(entriesByDate(state)).map(([d, list]) => [d, D.dayTotals(list, foods).kcal ?? 0]),
  );
  const adaptive = D.estimateAdaptiveTdee(state.weights ?? [], intakeByDate, ctx.today);
  const targets = D.computeTargets(profile, adaptive.status === 'ok' ? adaptive.tdee : undefined, new Date(`${ctx.today}T12:00:00Z`));
  return { profile, targets, adaptive };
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

  const trend = (D.trendWeights(state.weights ?? []) as Json[]).filter((w) => w.date <= ctx.today);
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
        targets: t ? { ...t.targets, today: dayTargetFor(state, ctx, ctx.today, t), explanation: D.explainTargets(t.profile, t.targets) } : null,
        energy_expenditure:
          t?.adaptive.status === 'ok'
            ? { source: 'adaptativo', tdee: r0(t.adaptive.tdee), weekly_change_kg: r1(t.adaptive.weeklyChangeKg), logged_days: t.adaptive.loggedDays }
            : { source: 'fórmula', note: 'Ainda faltam dias registrados ou pesagens para o gasto adaptativo.' },
        eaten_today: macros(D.dayTotals(today, foods)),
        entries_today: today.length,
        last_7_days: week.nutrition,
        weight_trend: week.weight,
        last_weight: weights.at(-1) ?? null,
        last_workout: workouts[0] ? describeWorkout(workouts[0], ex, false) : null,
        counts: {
          diary_entries: (state.entries ?? []).length,
          weigh_ins: weights.length,
          workouts: workouts.length,
          routines: Object.keys(state.routines ?? {}).length,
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
        days.push({ date: d, meals, totals: macros(D.dayTotals(list, foods)), target: dayTargetFor(state, ctx, d, t) });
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
        note: 'Sódio é limite máximo, não meta. Micronutrientes só contam alimentos que têm esse dado (TACO e rótulos completos).',
        days,
      };
    },
  },
  {
    name: 'get_weight_history',
    title: 'Pesagens',
    description: 'Pesagens no período (padrão: últimos 90 dias), com o peso de tendência (média móvel exponencial do app) e a variação semanal.',
    inputSchema: { type: 'object', properties: { start_date: DATE, end_date: DATE }, additionalProperties: false },
    readOnly: true,
    run: (state, args, ctx) => {
      const end = args.end_date ?? ctx.today;
      const start = args.start_date ?? addDays(end, -89);
      if (!isDate(start) || !isDate(end) || start > end) throw new ToolError('Datas inválidas (AAAA-MM-DD).');
      const all = [...(state.weights ?? [])].sort((a: Json, b: Json) => a.date.localeCompare(b.date));
      const trend = new Map((D.trendWeights(all) as Json[]).map((w) => [w.date, w.kg]));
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
      'Busca na base do app (Tabela TACO completa, suplementos e alimentos que o usuário cadastrou ou escaneou), com sinônimos regionais. Devolve id e valores por 100 g, e se o alimento pode ser corrigido (editable). Use o id em log_foods ou update_food.',
    inputSchema: {
      type: 'object',
      properties: { query: { type: 'string', minLength: 2 }, limit: { type: 'integer', minimum: 1, maximum: 30, default: 10 } },
      required: ['query'],
      additionalProperties: false,
    },
    readOnly: true,
    run: (state, args) => {
      const found = D.searchFoods(Object.values(allFoods(state)), String(args.query)).slice(0, args.limit ?? 10);
      return {
        foods: found.map((f: Json) => ({
          id: f.id,
          name: f.name,
          brand: f.brand,
          source: f.source,
          per100g: { ...macros(f.per100g), sodium_mg: r0(f.per100g.sodium) },
          editable: Boolean(state.customFoods?.[f.id]),
          ...(macroKcalCheck(f.per100g).warning ? { warning: macroKcalCheck(f.per100g).warning } : {}),
          serving: f.servingGrams ? { grams: f.servingGrams, description: f.servingDescription } : undefined,
        })),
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
      'Adiciona alimentos ao diário numa refeição (breakfast=café da manhã, lunch=almoço, snack=lanche, dinner=jantar, supper=ceia). Para cada item, informe food_id (de search_foods) e gramas; se o alimento não existir na base, informe name e per100g (kcal, protein, carbs, fat e, se souber, fiber e sodium em mg) para cadastrá-lo. Confirme com o usuário antes de registrar.',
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
              per100g: {
                type: 'object',
                properties: {
                  kcal: { type: 'number', minimum: 0, maximum: 950 },
                  protein: { type: 'number', minimum: 0, maximum: 100 },
                  carbs: { type: 'number', minimum: 0, maximum: 100 },
                  fat: { type: 'number', minimum: 0, maximum: 100 },
                  fiber: { type: 'number', minimum: 0, maximum: 100 },
                  sodium: { type: 'number', minimum: 0, maximum: 40000, description: 'mg por 100 g' },
                },
                required: ['kcal', 'protein', 'carbs', 'fat'],
                additionalProperties: false,
              },
              grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000 },
              note: { type: 'string', maxLength: 60, description: 'Como foi medido, ex.: "2 conchas"' },
            },
            required: ['grams'],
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
        if (!(item.grams > 0 && item.grams <= 5000)) throw new ToolError('Gramas devem estar entre 0 e 5000.');
        let food = item.food_id ? foods[item.food_id] : undefined;
        if (item.food_id && !food) throw new ToolError(`Alimento ${item.food_id} não existe. Use search_foods ou informe name e per100g.`);
        if (!food) {
          if (!item.name || !item.per100g) throw new ToolError('Cada item precisa de food_id, ou de name e per100g.');
          const p = item.per100g;
          food = {
            id: ctx.newId(),
            name: String(item.name).trim(),
            ...(item.brand ? { brand: String(item.brand).trim() } : {}),
            source: 'ai',
            kind: 'food',
            per100g: Object.fromEntries(Object.entries({ kcal: p.kcal, protein: p.protein, carbs: p.carbs, fat: p.fat, fiber: p.fiber, sodium: p.sodium }).filter(([, v]) => typeof v === 'number')),
            createdAt: ctx.nowIso,
          };
          customFoods[food.id] = food;
          foods[food.id] = food;
        }
        const entry = { id: ctx.newId(), date, meal: args.meal, foodId: food.id, grams: item.grams, ...(item.note ? { note: String(item.note) } : {}) };
        newEntries.push(entry);
        const check = item.per100g ? macroKcalCheck(food.per100g) : undefined;
        added.push({ entry_id: entry.id, food: food.name, grams: entry.grams, ...macros(D.scaleNutrients(food.per100g, entry.grams)), ...(check?.warning ? { warning: check.warning } : {}) });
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
      // Como o app: o perfil segue o peso de tendência, que ignora oscilações de água e sal.
      const trend = (D.trendWeights(weights) as Json[]).at(-1)?.kg;
      const trendKg = trend === undefined ? undefined : Math.round(trend * 10) / 10;
      if (state.profile && trendKg !== undefined && state.autoWeightFromLog !== false && Math.abs(state.profile.weightKg - trendKg) >= 0.05) {
        state.profile = { ...state.profile, weightKg: trendKg };
      }
      const t = targetsFor(state, ctx);
      return { saved: { date, kg }, trend_kg: trendKg, profile_weight_kg: state.profile?.weightKg, targets: t?.targets };
    },
  },
  {
    name: 'update_goals',
    title: 'Ajustar objetivo e metas',
    description:
      'Muda o objetivo e os parâmetros que definem as metas: goal (bulk = ganho de massa magra, recomp = recomposição, cut = definição), protein_per_kg (1,6–2,2 g/kg tem melhor evidência), activity, training_level (define o ritmo de ganho no bulk), meals_per_day, training_days por semana, carb_cycling e kcal_adjustment (ajuste manual em kcal/dia sobre a fórmula). O app recalcula kcal e macros; devolve as metas antes e depois. Confirme com o usuário antes.',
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
      state.profile = p;
      const after = targetsFor(state, ctx);
      return { before, after: after?.targets, explanation: after ? D.explainTargets(after.profile, after.targets) : undefined };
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
      'Corrige um alimento que o usuário cadastrou ou escaneou (nome, marca, valores por 100 g, porção). Só os campos informados mudam; o diário passa a usar os valores novos em todos os dias. Alimentos da Tabela TACO não podem ser editados. Avisa quando as kcal não batem com 4×proteína + 4×carboidrato + 9×gordura. Confirme com o usuário antes de gravar.',
    inputSchema: {
      type: 'object',
      properties: {
        food_id: { type: 'string' },
        name: { type: 'string', minLength: 2, maxLength: 120 },
        brand: { type: 'string', maxLength: 80, description: 'Texto vazio remove a marca' },
        per100g: {
          type: 'object',
          properties: {
            kcal: { type: 'number', minimum: 0, maximum: 950 },
            protein: { type: 'number', minimum: 0, maximum: 100 },
            carbs: { type: 'number', minimum: 0, maximum: 100 },
            fat: { type: 'number', minimum: 0, maximum: 100 },
            fiber: { type: 'number', minimum: 0, maximum: 100 },
            sugar: { type: 'number', minimum: 0, maximum: 100 },
            saturatedFat: { type: 'number', minimum: 0, maximum: 100 },
            sodium: { type: 'number', minimum: 0, maximum: 40000, description: 'mg por 100 g' },
          },
          additionalProperties: false,
        },
        serving_grams: { type: 'number', exclusiveMinimum: 0, maximum: 5000 },
        serving_description: { type: 'string', maxLength: 60 },
      },
      required: ['food_id'],
      additionalProperties: false,
    },
    readOnly: false,
    run: (state, args, ctx) => {
      const custom = state.customFoods ?? {};
      const old = custom[args.food_id];
      if (!old) {
        const isBase = (D.TACO_FOODS as Json[]).some((f) => f.id === args.food_id);
        throw new ToolError(
          isBase
            ? 'Esse alimento é da Tabela TACO e não pode ser editado. Para outros valores, cadastre um alimento novo (log_foods com name e per100g).'
            : 'Alimento não encontrado entre os cadastrados pelo usuário. Use search_foods para achar o id.',
        );
      }
      const food = structuredClone(old);
      if (args.name !== undefined) food.name = String(args.name).trim();
      if (args.brand !== undefined) {
        if (String(args.brand).trim()) food.brand = String(args.brand).trim();
        else delete food.brand;
      }
      if (args.per100g) {
        for (const [k, v] of Object.entries(args.per100g)) if (typeof v === 'number') food.per100g[k] = Math.round(v * 100) / 100;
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
