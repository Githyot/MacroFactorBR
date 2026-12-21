// Testes do conector (rodam em Deno: npm run mcp:test).

import { assert, assertEquals } from 'jsr:@std/assert@1';

import { createHandler, Deps, metadataUrl } from './server.ts';
import type { CatalogApi, CatalogHit } from './tools.ts';

const RESOURCE = 'https://ref.supabase.co/functions/v1/mcp';
const NOW = new Date('2026-12-18T15:00:00Z'); // 12h em São Paulo

function expoState() {
  return {
    profile: { sex: 'male', birthDate: '1995-05-10', heightCm: 178, weightKg: 80, activity: 'moderate', goal: 'bulk', proteinPerKg: 2, mealsPerDay: 4, trainingLevel: 'intermediate', trainingDays: 4 },
    customFoods: {
      'meu-whey': { id: 'meu-whey', name: 'Whey Marca X', source: 'label', per100g: { kcal: 400, protein: 80, carbs: 8, fat: 6 }, createdAt: '2026-12-01T00:00:00.000Z' },
    },
    entries: [
      { id: 'e1', date: '2026-12-18', meal: 'breakfast', foodId: 'meu-whey', grams: 30 },
      { id: 'e2', date: '2026-12-17', meal: 'lunch', foodId: 'meu-whey', grams: 60 },
    ],
    weights: [
      { date: '2026-12-10', kg: 79.6 },
      { date: '2026-12-17', kg: 80 },
    ],
    recipes: {},
    favorites: [],
    savedMeals: [],
    trainingDays: { '2026-12-18': true },
    habits: {},
    supplements: {},
    supplementLog: {},
    checkIns: [],
    measurements: [],
    photos: [],
    prices: {},
    aiUsage: {},
    workouts: [
      {
        id: 'w1',
        name: 'Peito e tríceps',
        startedAt: '2026-12-16T21:00:00.000Z',
        endedAt: '2026-12-16T22:10:00.000Z',
        exercises: [
          { exerciseId: 'supino-reto-barra', restSec: 120, sets: [
            { type: 'warmup', weightKg: 40, reps: 12, done: true },
            { type: 'normal', weightKg: 80, reps: 8, done: true },
            { type: 'normal', weightKg: 85, reps: 6, done: true },
          ] },
        ],
      },
    ],
    routines: {},
    customExercises: {},
    settings: { routineFolders: ['Push Pull Legs'] },
    updatedAt: '2026-12-18T10:00:00.000Z',
  };
}

function setup(initial: Record<string, unknown> | null = expoState(), catalog?: CatalogApi) {
  let row = initial ? { data: structuredClone(initial), updatedAt: '2026-12-18T10:00:00.000000+00:00' } : null;
  let saves = 0;
  let ids = 0;
  const deps: Deps = {
    resourceUrl: RESOURCE,
    authorizationServer: 'https://ref.supabase.co/auth/v1',
    authenticate: (token) => Promise.resolve(token === 'bom' ? { userId: 'u1' } : null),
    load: () => Promise.resolve(row ? structuredClone(row) : null),
    save: (_u, _t, data, prev, next) => {
      if (!row || row.updatedAt !== prev) return Promise.resolve(false);
      saves++;
      row = { data, updatedAt: next };
      return Promise.resolve(true);
    },
    now: () => NOW,
    newId: () => `id${++ids}`,
    catalog: catalog ? () => catalog : undefined,
  };
  const handle = createHandler(deps);
  const rpc = async (method: string, params: unknown = {}, token = 'bom') => {
    const res = await handle(
      new Request(RESOURCE, { method: 'POST', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) }),
    );
    return { status: res.status, body: res.status === 202 ? undefined : await res.json(), res };
  };
  const call = async (name: string, args: unknown = {}) => {
    const { body } = await rpc('tools/call', { name, arguments: args });
    return body.result as { isError: boolean; structuredContent: Record<string, any>; content: { text: string }[] };
  };
  return { handle, rpc, call, row: () => row, saves: () => saves };
}

Deno.test('sem token responde 401 apontando para o metadata do recurso', async () => {
  const { rpc } = setup();
  const { status, res } = await rpc('initialize', {}, '');
  assertEquals(status, 401);
  const www = res.headers.get('www-authenticate')!;
  assert(www.includes(`resource_metadata="${metadataUrl(RESOURCE)}"`));
  assert(/^[\x20-\x7e]*$/.test(www), 'WWW-Authenticate precisa ser só ASCII');
  const { status: s2 } = await rpc('initialize', {}, 'ruim');
  assertEquals(s2, 401);
});

Deno.test('metadata do recurso protegido aponta para o Supabase Auth', async () => {
  const { handle } = setup();
  const res = await handle(new Request(metadataUrl(RESOURCE)));
  const body = await res.json();
  assertEquals(body.resource, RESOURCE);
  assertEquals(body.authorization_servers, ['https://ref.supabase.co/auth/v1']);
});

Deno.test('initialize negocia a versão e notificações recebem 202', async () => {
  const { rpc, handle } = setup();
  const { body } = await rpc('initialize', { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 't', version: '1' } });
  assertEquals(body.result.protocolVersion, '2025-06-18');
  assertEquals(body.result.serverInfo.name, 'heavyfactor');
  const res = await handle(new Request(RESOURCE, { method: 'POST', headers: { authorization: 'Bearer bom' }, body: JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }) }));
  assertEquals(res.status, 202);
  const get = await handle(new Request(RESOURCE, { headers: { authorization: 'Bearer bom' } }));
  assertEquals(get.status, 405);
});

Deno.test('tools/list tem ferramentas de leitura e escrita com anotações', async () => {
  const { rpc } = setup();
  const { body } = await rpc('tools/list');
  const names = body.result.tools.map((t: { name: string }) => t.name);
  for (const n of ['get_overview', 'get_diary', 'get_nutrition_summary', 'get_weight_history', 'get_workouts', 'get_exercise_history', 'log_foods', 'log_weight', 'update_goals', 'save_routine']) {
    assert(names.includes(n), n);
  }
  const log = body.result.tools.find((t: { name: string }) => t.name === 'log_foods');
  assertEquals(log.annotations.readOnlyHint, false);
});

Deno.test('get_overview calcula metas e o que foi comido hoje no fuso de São Paulo', async () => {
  const { call } = setup();
  const r = await call('get_overview');
  assertEquals(r.isError, false);
  const o = r.structuredContent;
  assertEquals(o.today, '2026-12-18');
  assertEquals(o.targets.protein, 160);
  assertEquals(o.eaten_today.protein, 24);
  assertEquals(o.last_weight.kg, 80);
  assertEquals(o.last_workout.name, 'Peito e tríceps');
});

Deno.test('get_diary e get_nutrition_summary', async () => {
  const { call } = setup();
  const d = (await call('get_diary', { start_date: '2026-12-17', end_date: '2026-12-18' })).structuredContent;
  assertEquals(d.days.length, 2);
  assertEquals(d.days[0].meals['Almoço'][0].protein, 48);
  const s = (await call('get_nutrition_summary', { start_date: '2026-12-01', end_date: '2026-12-18' })).structuredContent;
  assertEquals(s.logged_days, 2);
  assertEquals(s.daily_averages.protein.value, 36);
  const bad = await call('get_diary', { start_date: '2026-01-01', end_date: '2026-12-18' });
  assertEquals(bad.isError, true);
});

Deno.test('treinos: histórico do exercício ignora aquecimento', async () => {
  const { call } = setup();
  const w = (await call('get_workouts')).structuredContent;
  assertEquals(w.total, 1);
  assertEquals(w.workouts[0].volume_kg, 80 * 8 + 85 * 6);
  const h = (await call('get_exercise_history', { name: 'supino reto barra' })).structuredContent;
  assertEquals(h.exercise.id, 'supino-reto-barra');
  assertEquals(h.personal_records.heaviestKg, 85);
  assertEquals(h.sessions[0].sets.length, 2);
});

Deno.test('log_foods grava no diário, cadastra alimento novo e marca updatedAt', async () => {
  const { call, row, saves } = setup();
  const found = (await call('search_foods', { query: 'arroz cozido' })).structuredContent;
  const rice = found.foods[0];
  assert(rice.id.startsWith('taco-'));
  const r = await call('log_foods', {
    meal: 'lunch',
    items: [
      { food_id: rice.id, grams: 150, note: '3 colheres' },
      { name: 'Frango da marmita', per100g: { kcal: 165, protein: 31, carbs: 0, fat: 3.6 }, grams: 200 },
    ],
  });
  assertEquals(r.isError, false);
  assertEquals(r.structuredContent.added.length, 2);
  assertEquals(saves(), 1);
  const data = row()!.data as any;
  assertEquals(data.entries.length, 4);
  const novo = data.entries[3];
  assertEquals(novo.date, '2026-12-18');
  assertEquals(data.customFoods[novo.foodId].name, 'Frango da marmita');
  assertEquals(data.customFoods[novo.foodId].createdAt, '2026-12-18T15:00:00Z');
  assertEquals(data.updatedAt, NOW.toISOString());
  assertEquals(row()!.updatedAt, NOW.toISOString());
});

Deno.test('escrita com conflito tenta de novo; erros de validação não gravam', async () => {
  const s = setup();
  const bad = await s.call('log_foods', { meal: 'lunch', items: [{ food_id: 'nao-existe', grams: 100 }] });
  assertEquals(bad.isError, true);
  assertEquals(s.saves(), 0);
  const w = await s.call('log_weight', { kg: 81.2 });
  assertEquals(w.isError, false);
  const data = s.row()!.data as any;
  assertEquals(data.weights.at(-1), { date: '2026-12-18', kg: 81.2 });
  // O perfil segue a tendência (79,6 → 80 → 81,2), não a pesagem do dia.
  assertEquals(data.profile.weightKg, w.structuredContent.trend_kg);
  assert(w.structuredContent.trend_kg > 80 && w.structuredContent.trend_kg < 81.2);
});

Deno.test('update_goals recalcula metas', async () => {
  const { call } = setup();
  const r = (await call('update_goals', { goal: 'cut', protein_per_kg: 2.2 })).structuredContent;
  assert(r.after.kcal < r.before.kcal);
  assertEquals(r.after.protein, 176);
});

Deno.test('save_routine cria rotina compatível com os dois apps', async () => {
  const { call, row } = setup();
  const r = await call('save_routine', {
    name: 'Push A',
    folder: 'PPL',
    exercises: [{ exercise_id: 'supino-reto-barra', sets: 4, rep_min: 6, rep_max: 10, rest_sec: 150 }],
  });
  assertEquals(r.isError, false);
  const data = row()!.data as any;
  const routine = Object.values(data.routines)[0] as any;
  assertEquals(routine.exercises[0].repRange, [6, 10]);
  assert(routine.exercises[0].uid);
  assertEquals(data.settings.routineFolders, ['Push Pull Legs', 'PPL']);
  const bad = await call('save_routine', { name: 'X', exercises: [{ exercise_id: 'inventado', sets: 3, rep_min: 8, rep_max: 12 }] });
  assertEquals(bad.isError, true);
});

Deno.test('lê o formato do app de iPhone (trainingDays em lista, birthDate ISO)', async () => {
  const st: any = expoState();
  st.trainingDays = ['2026-12-18'];
  st.profile.birthDate = '1995-05-10T03:00:00Z';
  delete st.updatedAt;
  const { call } = setup(st);
  const o = (await call('get_overview')).structuredContent;
  assertEquals(o.targets.today.training_day, true);
  assertEquals(o.profile.birthDate, '1995-05-10');
});

Deno.test('sem dados sincronizados explica o que fazer', async () => {
  const { call } = setup(null);
  const r = await call('get_overview');
  assertEquals(r.isError, true);
  assert(r.content[0].text.includes('entre com o mesmo e-mail'));
});

Deno.test('get_overview traz média dos últimos 7 dias e tendência do peso na semana', async () => {
  const { call } = setup();
  const o = (await call('get_overview')).structuredContent;
  assertEquals(o.last_7_days.start_date, '2026-12-11');
  assertEquals(o.last_7_days.end_date, '2026-12-17');
  assertEquals(o.last_7_days.logged_days, 1);
  assertEquals(o.last_7_days.average.kcal, 240);
  assertEquals(o.weight_trend.as_of, '2026-12-17');
  assertEquals(o.weight_trend.trend_kg_week_before, 79.6);
  assert(o.weight_trend.change_kg_per_week > 0);
});

Deno.test('edit_workout corrige e apaga séries; recorde deixa de contar o erro', async () => {
  const { call, row } = setup();
  const h = (await call('get_exercise_history', { name: 'supino reto barra' })).structuredContent;
  const s = h.sessions[0].sets.find((x: any) => x.kg === 85);
  assertEquals([h.sessions[0].workout_id, s.exercise_index, s.set_index], ['w1', 0, 2]);
  const r = await call('edit_workout', {
    workout_id: 'w1',
    set_changes: [
      { exercise_index: 0, set_index: 2, kg: 58.5, reps: 7.4 },
      { exercise_index: 0, set_index: 0, delete: true },
    ],
  });
  assertEquals(r.isError, false);
  assertEquals(r.structuredContent.changed_sets[0].before.kg, 85);
  const sets = (row()!.data as any).workouts[0].exercises[0].sets;
  assertEquals(sets.length, 2);
  assertEquals(sets[1], { type: 'normal', weightKg: 58.5, reps: 7, done: true });
  const bad = await call('edit_workout', { workout_id: 'w1', set_changes: [{ exercise_index: 0, set_index: 9, kg: 1 }] });
  assertEquals(bad.isError, true);
  const empty = await call('edit_workout', { workout_id: 'w1', remove_exercise_indexes: [0] });
  assertEquals(empty.isError, true);
});

Deno.test('update_food corrige alimento cadastrado e avisa macros incoerentes', async () => {
  const { call, row } = setup();
  const r = await call('update_food', { food_id: 'meu-whey', name: 'Whey X', per100g: { kcal: 600 } });
  assertEquals(r.isError, false);
  assertEquals(r.structuredContent.after.per100g.kcal, 600);
  assertEquals(r.structuredContent.after.per100g.protein, 80);
  assert(r.structuredContent.check.warning);
  assertEquals(r.structuredContent.diary_entries_affected, 2);
  assertEquals((row()!.data as any).customFoods['meu-whey'].name, 'Whey X');
  const ok = (await call('update_food', { food_id: 'meu-whey', per100g: { kcal: 406 } })).structuredContent;
  assertEquals(ok.check.warning, undefined);
  const missing = await call('update_food', { food_id: 'nao-existe', per100g: { kcal: 1 } });
  assertEquals(missing.isError, true);
});

Deno.test('update_food em alimento da TACO salva uma cópia do usuário com o mesmo id, nos dois formatos', async () => {
  for (const state of [expoState(), swiftState()]) {
    const { call, row } = setup(state as any);
    const id = (await call('search_foods', { query: 'arroz cozido' })).structuredContent.foods[0].id;
    const r = await call('update_food', { food_id: id, name: 'Arroz da casa', per100g: { kcal: 130, phosphorus: 30 } });
    assertEquals(r.isError, false);
    const saved = (row()!.data as any).customFoods[id];
    assertEquals(saved.id, id);
    assertEquals(saved.name, 'Arroz da casa');
    assertEquals(saved.source, 'taco');
    assertEquals(saved.per100g.kcal, 130);
    assert(saved.per100g.protein > 0);
    assert(!/\.\d{3}Z$/.test(saved.createdAt));
  }
});

function swiftState() {
  const st: any = expoState();
  for (const k of ['recipes', 'settings', 'habits', 'photos', 'prices', 'aiUsage']) delete st[k];
  st.savedMeals = {};
  st.trainingDays = [];
  st.profile.birthDate = '1995-05-10T03:00:00Z';
  Object.assign(st, { bodyFatLog: [], stepsLog: {}, goalHistory: [], expenditureDynamic: true, autoWeightFromLog: true });
  return st;
}

Deno.test('pratos salvos no formato do iPhone: criar, registrar, editar e apagar', async () => {
  const { call, row } = setup(swiftState());
  const r = await call('save_saved_meal', { name: 'Shake', meal: 'breakfast', items: [{ food_id: 'meu-whey', grams: 30 }] });
  assertEquals(r.isError, false);
  const id = r.structuredContent.saved.id;
  const saved = (row()!.data as any).savedMeals[id];
  assertEquals(saved.meal, 'breakfast');
  assert(saved.items[0].id && saved.createdAt && !saved.createdAt.includes('.'));
  assertEquals((await call('list_saved_meals')).structuredContent.saved_meals[0].totals.kcal, 120);
  const log = await call('log_saved_meal', { meal_id: id, meal: 'snack', scale: 2 });
  assertEquals(log.structuredContent.added[0].grams, 60);
  assert((row()!.data as any).savedMeals[id].lastUsedAt);
  await call('save_saved_meal', { meal_id: id, name: 'Shake duplo', items: [{ food_id: 'meu-whey', grams: 60 }] });
  assertEquals((row()!.data as any).savedMeals[id].meal, 'breakfast');
  assertEquals((await call('delete_saved_meal', { meal_id: id })).isError, false);
  assertEquals((row()!.data as any).savedMeals, {});
  assertEquals((await call('save_recipe', { name: 'X', ingredients: [{ food_id: 'meu-whey', grams: 10 }] })).isError, true);
});

Deno.test('pratos e receitas no formato Expo', async () => {
  const { call, row } = setup();
  const m = (await call('save_saved_meal', { name: 'Shake', items: [{ food_id: 'meu-whey', grams: 30 }] })).structuredContent;
  assertEquals((row()!.data as any).savedMeals, [{ id: m.saved.id, name: 'Shake', items: [{ foodId: 'meu-whey', grams: 30 }] }]);
  const rice = (await call('search_foods', { query: 'arroz cozido' })).structuredContent.foods[0];
  const r = (await call('save_recipe', { name: 'Marmita', ingredients: [{ food_id: rice.id, grams: 500 }, { food_id: 'meu-whey', grams: 100 }], portions: 4 })).structuredContent;
  assertEquals(r.saved.per_portion.grams, 150);
  const log = await call('log_foods', { meal: 'lunch', items: [{ food_id: r.saved.food_id, grams: 150 }] });
  assertEquals(log.isError, false);
  const del = (await call('delete_recipe', { recipe_id: r.saved.id })).structuredContent;
  assertEquals(del.archived, true);
  assertEquals((await call('list_recipes')).structuredContent.recipes.length, 0);
});

Deno.test('alimentos, diário, favoritos e dia de treino', async () => {
  const { call, row } = setup(swiftState());
  const f = (await call('create_food', { name: 'Croissant', per100g: { kcal: 305, protein: 6, carbs: 30, fat: 8 } })).structuredContent;
  assert(f.check.warning);
  assertEquals((await call('set_favorite', { food_id: f.created.id, favorite: true })).structuredContent.favorite, true);
  assertEquals((await call('delete_food', { food_id: f.created.id })).structuredContent.archived, false);
  assertEquals((row()!.data as any).favorites, []);
  const u = (await call('update_diary_entry', { entry_id: 'e1', grams: 45, meal: 'snack' })).structuredContent;
  assertEquals([u.before.grams, u.after.grams, u.after.meal], [30, 45, 'snack']);
  assertEquals((await call('copy_meal', { from_date: '2026-12-17', meal: 'lunch' })).structuredContent.copied, 1);
  await call('set_training_day', { training: true });
  assertEquals((row()!.data as any).trainingDays, ['2026-12-18']);
  await call('log_steps', { steps: 8123 });
  assertEquals((row()!.data as any).stepsLog, { '2026-12-18': 8123 });
});

Deno.test('perfil, configurações e histórico de metas no iPhone', async () => {
  const { call, row } = setup(swiftState());
  const p = (await call('update_profile', { goal_weight_kg: 85, weekly_rate_pct: 0.3, birth_date: '1995-06-01', macro_program: 'lowFat' })).structuredContent;
  assertEquals(p.profile.birthDate, '1995-06-01');
  const data = row()!.data as any;
  assertEquals(data.profile.birthDate, '1995-06-01T03:00:00Z');
  assertEquals(data.goalHistory.length, 1);
  assertEquals(data.goalHistory[0].weeklyRatePct, 0.3);
  await call('update_goals', { goal: 'cut' });
  assertEquals((row()!.data as any).goalHistory.at(-1).weeklyRatePct, -0.3);
  assertEquals((await call('update_settings', { dynamic_expenditure: false })).structuredContent.dynamic_expenditure, false);
  assertEquals((await call('update_settings', { color_mode: 'dark' })).isError, true);
});

Deno.test('corpo: gordura e medidas nos dois formatos', async () => {
  const s = setup(swiftState());
  await s.call('log_body_fat', { pct: 15.2 });
  await s.call('log_measurements', { cm: { waist: 82, leftBicep: 38 } });
  await s.call('log_measurements', { cm: { chest: 104 } });
  const d = s.row()!.data as any;
  assertEquals(d.bodyFatLog, [{ date: '2026-12-18', pct: 15.2, source: 'app' }]);
  assertEquals(d.measurements, [{ date: '2026-12-18', cm: { waist: 82, leftBicep: 38, chest: 104 } }]);
  const m = (await s.call('get_body_metrics')).structuredContent;
  assertEquals(m.body_fat[0].pct, 15.2);
  const e = setup();
  await e.call('log_measurements', { cm: { waist: 82, leftBicep: 38 } });
  await e.call('log_body_fat', { pct: 15 });
  assertEquals((e.row()!.data as any).measurements, [{ date: '2026-12-18', waistCm: 82, armCm: 38, bodyFatPct: 15 }]);
});

Deno.test('suplementos e treinos: criar, marcar, registrar e apagar', async () => {
  const { call, row } = setup(swiftState());
  const s = (await call('save_supplement', { name: 'Creatina', kind: 'suplemento', dose: 5, unit: 'g' })).structuredContent;
  await call('log_supplement', { supplement_id: s.saved.id, doses: 1 });
  assertEquals((row()!.data as any).supplementLog['2026-12-18'][s.saved.id], 1);
  assertEquals((await call('delete_supplement', { supplement_id: s.saved.id })).structuredContent.archived, true);
  const w = (await call('log_workout', { name: 'Pernas', started_at: '2026-12-18T09:00:00-03:00', duration_min: 50, exercises: [{ exercise_id: 'supino-reto-barra', sets: [{ kg: 60, reps: 10 }] }] })).structuredContent;
  assertEquals(w.saved.duration_min, 50);
  const saved = (row()!.data as any).workouts.find((x: any) => x.name === 'Pernas');
  assertEquals([saved.startedAt, saved.endedAt], ['2026-12-18T12:00:00Z', '2026-12-18T12:50:00Z']);
  assertEquals((await call('delete_workout', { workout_id: saved.id })).isError, false);
  assertEquals((row()!.data as any).workouts.length, 1);
});

Deno.test('peso de tendência igual ao do iPhone: recomeça depois de uma pausa longa', async () => {
  const { trendWeights } = await import('./tools.ts');
  const t = trendWeights([
    { date: '2025-08-01', kg: 63.6 },
    { date: '2025-08-02', kg: 63.6 },
    { date: '2026-05-01', kg: 72 },
    { date: '2026-05-02', kg: 71 },
    { date: '2026-05-04', kg: 72 },
  ]);
  assertEquals(t[2].kg, 72); // pausa de 9 meses: recomeça
  assertEquals(t[3].kg, 71.5); // segunda do trecho: média simples
  // terceira: max(1 - 0,9², 1/3) = 1/3
  assertEquals(Math.round(t[4].kg * 1000) / 1000, 71.667);
});

Deno.test('água: soma ao dia, meta com dia de treino e só no iPhone', async () => {
  const { waterGoalMl } = await import('./tools.ts');
  assertEquals(waterGoalMl(80, 'male', false), 2800);
  assertEquals(waterGoalMl(50, 'female', true), 2300); // 1750 + 500, arredonda 22,5 para cima como o Swift
  assertEquals(waterGoalMl(50, 'male', false), 2000);
  const { call, row } = setup(swiftState());
  await call('log_water', { ml: 473 });
  const r = (await call('log_water', { ml: 500 })).structuredContent;
  assertEquals([r.before_ml, r.ml], [473, 973]);
  assertEquals((row()!.data as any).waterLog, { '2026-12-18': 973 });
  const w = (await call('get_water', { start_date: '2026-12-16', end_date: '2026-12-18' })).structuredContent;
  // 16/12 teve treino concluído: 80 kg × 35 = 2800 + 500.
  assertEquals(w.days[0].goal_ml, 3300);
  assertEquals(w.days[2].goal_ml, 2800);
  await call('log_water', { set_total_ml: 0 });
  assertEquals((row()!.data as any).waterLog, {});
  assertEquals((await setup().call('log_water', { ml: 200 })).isError, true);
});

Deno.test('água: bebidas do diário contam pelo teor de água (iPhone e Expo)', async () => {
  const { beverageKind } = await import('./tools.ts');
  assertEquals(beverageKind('Refrigerante, tipo cola')?.waterPer100g, 89);
  assertEquals(beverageKind('Coca-Cola Zero')?.waterPer100g, 99);
  assertEquals(beverageKind('Café, infusão 10%')?.label, 'Café');
  assertEquals(beverageKind('Leite, de vaca, integral')?.waterPer100g, 88);
  assertEquals(beverageKind('Coco, água de')?.label, 'Água de coco');
  for (const n of ['Café, pó, torrado', 'Cerveja, pilsen', 'Atum, conserva em água', 'Chocolate, ao leite', 'Doce de leite', 'Tomate, cru']) {
    assertEquals(beverageKind(n), undefined, n);
  }
  for (const initial of [swiftState(), expoState()]) {
    const { call } = setup(initial);
    const r = await call('log_foods', { meal: 'lunch', items: [{ name: 'Refrigerante, tipo cola', per100g: { kcal: 42, protein: 0, carbs: 10.5, fat: 0 }, grams: 350 }] });
    assertEquals(r.isError, false, JSON.stringify(r));
    const w = (await call('get_water', { start_date: '2026-12-18', end_date: '2026-12-18' })).structuredContent;
    assertEquals(w.days[0].drinks_ml, 312, JSON.stringify(w.days[0]));
    assertEquals(w.days[0].ml, w.days[0].logged_ml + 312);
  }
});

// ---------- base de alimentos do HeavyFactor ----------

const LEITE: CatalogHit = {
  id: 'off-7898080640611', source: 'off', barcode: '7898080640611', name: 'Leite UHT integral', brand: 'Italac', category: null,
  per100g: { kcal: 59, protein: 3.1, carbs: 4.8, fat: 3, sodium: 55, inventado: 9 }, serving_grams: 200, serving_description: '1 copo (200 ml)', liquid: true, status: 'verified',
};
const WHEY_ROTULO: CatalogHit = {
  id: 'shared-6f1c', source: 'shared', barcode: '0789100000001', name: 'Whey Isolado', brand: 'Marca Y', category: null,
  per100g: { kcal: 390, protein: 90, carbs: 6.7, fat: 0 }, serving_grams: 30, serving_description: null, liquid: false, status: 'pending',
};
const ARROZ_TACO: CatalogHit = {
  id: 'taco-3', source: 'taco', barcode: null, name: 'Arroz, tipo 1, cozido', brand: null, category: 'Cereais e derivados',
  per100g: { kcal: 128, protein: 2.5, carbs: 28.1, fat: 0.2 }, serving_grams: null, serving_description: null, liquid: false, status: 'verified',
};

function fakeCatalog(hits: CatalogHit[] = [LEITE, WHEY_ROTULO, ARROZ_TACO]) {
  const calls: string[] = [];
  const api: CatalogApi = {
    search: (q) => {
      calls.push(`search:${q}`);
      return Promise.resolve(hits);
    },
    byBarcode: (code) => {
      calls.push(`barcode:${code}`);
      return Promise.resolve(hits.filter((h) => h.barcode && h.barcode.replace(/^0+/, '') === code.replace(/^0+/, '')));
    },
    items: (ids) => {
      calls.push(`items:${ids.join(',')}`);
      return Promise.resolve(hits.filter((h) => ids.includes(h.id)));
    },
  };
  return { api, calls };
}

Deno.test('search_foods junta a conta e a base, sem repetir o que a conta já tem', async () => {
  const st: any = expoState();
  st.customFoods['meu-leite'] = { id: 'meu-leite', name: 'Leite', barcode: '7898080640611', source: 'label', per100g: { kcal: 60, protein: 3, carbs: 5, fat: 3 }, createdAt: '2026-12-01T00:00:00.000Z' };
  const { api } = fakeCatalog();
  const { call } = setup(st, api);
  const r = (await call('search_foods', { query: 'leite' })).structuredContent;
  assert(r.foods.length > 0);
  const ids = r.from_catalog.map((f: any) => f.id);
  // leite já cadastrado pelo código de barras e arroz da TACO (já no app) ficam fora
  assertEquals(ids, ['shared-6f1c']);
  assertEquals(r.from_catalog[0].source, 'Rótulo enviado por usuários');
  assert(r.from_catalog[0].note);
  assertEquals(r.note, undefined);
});

Deno.test('search_foods segue sem a base quando ela falha', async () => {
  const api: CatalogApi = { search: () => Promise.reject(new Error('fora')), byBarcode: () => Promise.reject(new Error('fora')), items: () => Promise.resolve([]) };
  const r = (await setup(expoState(), api).call('search_foods', { query: 'whey' })).structuredContent;
  assertEquals(r.from_catalog, []);
  assert(r.note.includes('não respondeu'));
  assert(r.foods.some((f: any) => f.id === 'meu-whey'));
});

Deno.test('lookup_barcode: conta primeiro, depois a base (com ou sem zero na frente)', async () => {
  const st: any = expoState();
  st.customFoods['meu-whey'].barcode = '7891234567895';
  const { api, calls } = fakeCatalog();
  const { call } = setup(st, api);
  const mine = (await call('lookup_barcode', { barcode: '7891234567895' })).structuredContent;
  assertEquals([mine.where, mine.food.id], ['conta', 'meu-whey']);
  const leite = (await call('lookup_barcode', { barcode: '07898080640611' })).structuredContent;
  assertEquals([leite.found, leite.food.id, leite.food.serving.grams], [true, 'off-7898080640611', 200]);
  const none = (await call('lookup_barcode', { barcode: '7890000000000' })).structuredContent;
  assertEquals(none.found, false);
  assert(none.next.includes('create_food'));
  assert(calls.includes('barcode:07898080640611'));
});

Deno.test('log_foods com alimento da base copia para a conta no formato Expo', async () => {
  const { api, calls } = fakeCatalog();
  const { call, row } = setup(expoState(), api);
  const r = await call('log_foods', { meal: 'breakfast', items: [{ food_id: 'off-7898080640611', grams: 200 }, { food_id: 'meu-whey', grams: 30 }] });
  assertEquals(r.isError, false);
  assertEquals(r.structuredContent.added[0].kcal, 118);
  assertEquals(calls, ['items:off-7898080640611']);
  const data = row()!.data as any;
  const f = data.customFoods['off-7898080640611'];
  assertEquals(f.source, 'openfoodfacts');
  assertEquals(f.liquid, true);
  assertEquals(f.servingGrams, 200);
  assertEquals(f.per100g, { kcal: 59, protein: 3.1, carbs: 4.8, fat: 3, sodium: 55 }); // chave desconhecida some
  assert(data.entries.some((e: any) => e.foodId === 'off-7898080640611' && e.grams === 200));
  // segunda vez já está na conta: não busca de novo
  await call('log_foods', { meal: 'lunch', items: [{ food_id: 'off-7898080640611', grams: 100 }] });
  assertEquals(calls.length, 1);
});

Deno.test('alimento da base no formato do iPhone: sem campos do Expo, data sem milissegundos', async () => {
  const { api } = fakeCatalog();
  const { call, row } = setup(swiftState(), api);
  const r = await call('save_saved_meal', { name: 'Café', items: [{ food_id: 'off-7898080640611', grams: 200 }, { food_id: 'shared-6f1c', grams: 30 }] });
  assertEquals(r.isError, false);
  const data = row()!.data as any;
  const leite = data.customFoods['off-7898080640611'];
  assertEquals([leite.source, leite.liquid, leite.createdAt], ['openfoodfacts', undefined, '2026-12-18T15:00:00Z']);
  const whey = data.customFoods['shared-6f1c'];
  assertEquals([whey.source, whey.sharedId], ['shared', undefined]);
  assertEquals((await call('set_favorite', { food_id: 'shared-6f1c', favorite: true })).isError, false);
});

Deno.test('id da base que não existe continua dando erro e não grava', async () => {
  const { api } = fakeCatalog();
  const s = setup(expoState(), api);
  const r = await s.call('log_foods', { meal: 'lunch', items: [{ food_id: 'off-000', grams: 100 }] });
  assertEquals(r.isError, true);
  assertEquals(s.saves(), 0);
});

Deno.test('log_foods com fruta pesada inteira desconta a casca nos dois formatos', async () => {
  const { TACO_FOODS } = await import('./domain.generated.js');
  const banana = TACO_FOODS.find((f: any) => f.name === 'Banana, prata, crua')!.id;
  const expo = setup();
  const r = (await expo.call('log_foods', { meal: 'snack', items: [{ food_id: banana, grams: 100, weighed_whole: true }] })).structuredContent;
  assertEquals([r.added[0].grams, r.added[0].weighed_with_peel], [71, 100]);
  const e = (expo.row()!.data as any).entries.at(-1);
  assertEquals([e.grams, e.note], [71, '100 g com casca (pesei inteira)']);
  const sw = setup(swiftState());
  await sw.call('log_foods', { meal: 'snack', items: [{ food_id: banana, grams: 150, weighed_whole: true }] });
  const e2 = (sw.row()!.data as any).entries.at(-1);
  assertEquals([e2.grams, e2.portion, e2.quantity], [106.5, 'g com casca (pesei inteira)', 150]);
  const bad = await expo.call('log_foods', { meal: 'snack', items: [{ food_id: 'meu-whey', grams: 30, weighed_whole: true }] });
  assertEquals(bad.isError, true);
});

Deno.test('get_food_tips: dicas com fonte pelo id, pela base ou pelo nome', async () => {
  const { TACO_FOODS } = await import('./domain.generated.js');
  const feijao = TACO_FOODS.find((f: any) => f.name === 'Feijão, carioca, cru')!.id;
  const { api } = fakeCatalog([{ ...LEITE, id: 'off-1', name: 'Arroz integral Tio João', category: null }]);
  const { call } = setup(expoState(), api);
  const r = (await call('get_food_tips', { food_id: feijao })).structuredContent;
  assertEquals(r.tips.map((t: any) => t.title), ['Feijão sem gases: molho de 8 horas', 'Nunca cru ou mal cozido']);
  assert(r.tips[0].sources[0].url.startsWith('https://'));
  const off = (await call('get_food_tips', { food_id: 'off-1' })).structuredContent;
  assertEquals(off.tips[0].kind, 'Preparo');
  const maca = (await call('get_food_tips', { name: 'maçã gala' })).structuredContent;
  assert(maca.tips.some((t: any) => t.title === 'Pode comer a casca'));
  assert((await call('get_food_tips', { name: 'whey' })).structuredContent.note);
});

Deno.test('açúcares: grava sugars (aceita sugar) e conserta alimentos antigos ao gravar', async () => {
  const st: any = swiftState();
  st.customFoods.velho = { id: 'velho', name: 'Pão', source: 'manual', per100g: { kcal: 250, protein: 8, carbs: 50, fat: 2, sugar: 5 }, createdAt: '2026-12-01T00:00:00Z' };
  const { call, row } = setup(st);
  const f = (await call('create_food', { name: 'Bolo', per100g: { kcal: 400, protein: 5, carbs: 60, fat: 15, sugar: 30 } })).structuredContent;
  const data = row()!.data as any;
  assertEquals(data.customFoods[f.created.id].per100g.sugars, 30);
  assertEquals('sugar' in data.customFoods[f.created.id].per100g, false);
  assertEquals(data.customFoods.velho.per100g, { kcal: 250, protein: 8, carbs: 50, fat: 2, sugars: 5 });
  await call('update_food', { food_id: f.created.id, per100g: { sugars: 25 } });
  assertEquals((row()!.data as any).customFoods[f.created.id].per100g.sugars, 25);
});

Deno.test('micronutrientes novos: Expo e iPhone atualizado guardam; iPhone antigo recebe só as chaves que conhece', async () => {
  const per100g = { kcal: 208, protein: 25, carbs: 0, fat: 12, phosphorus: 578, selenium: 40, omega3: 1.2, epaDha: 0.9 };
  for (const [state, keeps] of [[expoState(), true], [{ ...swiftState(), nutrientFormat: 2 }, true], [swiftState(), false]] as const) {
    const { call, row } = setup(state as any);
    const f = (await call('create_food', { name: 'Sardinha', per100g })).structuredContent;
    const saved = (row()!.data as any).customFoods[f.created.id].per100g;
    assertEquals(saved.protein, 25);
    assertEquals(saved.phosphorus, keeps ? 578 : undefined);
    assertEquals(saved.epaDha, keeps ? 0.9 : undefined);
  }
});

Deno.test('save_supplement grava vitaminas e minerais por dose (e apaga com objeto vazio)', async () => {
  const { call, row } = setup(expoState());
  const r = (await call('save_supplement', { name: 'Óleo de peixe', kind: 'suplemento', dose: 1, unit: 'cápsula', nutrients: { epaDha: 0.5, vitaminE: 2 } })).structuredContent;
  assertEquals((row()!.data as any).supplements[r.saved.id].nutrients, { epaDha: 0.5, vitaminE: 2 });
  await call('save_supplement', { supplement_id: r.saved.id, name: 'Óleo de peixe', kind: 'suplemento', dose: 1, unit: 'cápsula', nutrients: {} });
  assertEquals('nutrients' in (row()!.data as any).supplements[r.saved.id], false);
});

Deno.test('lista de compras pelos pratos da semana, nos dois formatos: peso cru, marcar, preço e histórico', async () => {
  for (const state of [expoState(), swiftState()]) {
    const { call, row } = setup(state as any);
    const almoco = (await call('save_saved_meal', { name: 'Almoço', meal: 'lunch', items: [{ food_id: 'taco-3', grams: 120 }, { food_id: 'taco-410', grams: 130 }] }))
      .structuredContent.saved.id;
    const cafe = (await call('save_saved_meal', { name: 'Café', items: [{ food_id: 'taco-488', grams: 150 }] })).structuredContent.saved.id;
    const g = await call('generate_shopping_list', { meals: [{ meal_id: almoco, times: 7 }, { meal_id: cafe, times: 7 }] });
    assertEquals(g.isError, false, g.content[0].text);
    const items = g.structuredContent.sections.flatMap((s: any) => s.items);
    const arroz = items.find((i: any) => i.name === 'Arroz, tipo 1');
    assertEquals([arroz.amount, arroz.unit, arroz.cooked_grams_in_plan], [300, 'g', 840]);
    assertEquals(items.find((i: any) => i.name.startsWith('Ovo')).amount, 21);
    assertEquals(g.structuredContent.sections[0].section, 'protein');

    const u = await call('update_shopping_list', {
      update: [{ item_id: arroz.item_id, checked: true, price_brl: 6 }],
      add: [{ name: 'Sal', amount: 1, unit: 'kg' }],
    });
    assertEquals(u.isError, false, u.content[0].text);
    const list = (row()!.data as any).shoppingList;
    assertEquals(list.items[arroz.item_id].checked, true);
    assertEquals(list.items[arroz.item_id].priceBrl, 6);
    const sal: any = Object.values(list.items).find((i: any) => i.name === 'Sal');
    assertEquals([sal.category, sal.manual, sal.unit], ['pantry', true, 'kg']);
    assertEquals(u.structuredContent.total_paid_brl, 6);
    assertEquals((await call('update_shopping_list', { update: [{ item_id: arroz.item_id, unit: 'litro' }] })).isError, true);

    const c = await call('close_shopping_week');
    assertEquals(c.structuredContent.closed.total_paid_brl, 6);
    const after = (row()!.data as any);
    assertEquals(Object.keys(after.shoppingList.items).length, 0);
    assertEquals(after.shoppingList.plan.length, 2);
    assertEquals(after.shoppingHistory[0].startDate, '2026-12-18');

    // Semana seguinte: arroz mais caro aparece com a variação.
    await call('generate_shopping_list', { meals: [{ meal_id: almoco, times: 7 }] });
    await call('update_shopping_list', { update: [{ item_id: arroz.item_id, price_brl: 6.6 }] });
    const now = (await call('get_shopping_list')).structuredContent.sections.flatMap((s: any) => s.items).find((i: any) => i.item_id === arroz.item_id);
    assertEquals([now.unit_price_brl, now.previous_unit_price_brl, now.price_change_pct], [22, 20, 10]);
    const h = await call('get_shopping_history');
    assertEquals(h.structuredContent.weeks.length, 1);
    assertEquals(h.structuredContent.items[0].last_unit_price_brl, 20);
    const d = await call('delete_shopping_week', { week_id: h.structuredContent.weeks[0].week_id });
    assertEquals(d.isError, false);
    assertEquals((row()!.data as any).shoppingHistory.length, 0);
  }
});

Deno.test('lote no iPhone: peso pronto, porções, registrar por porção ou gramas prontos e editar o peso depois', async () => {
  const { call, row } = setup(swiftState());
  const r = await call('save_saved_meal', { name: 'Batata airfryer', items: [{ food_id: 'taco-89', grams: 1800 }], cooked_weight_g: 1260, servings: 8 });
  assertEquals(r.isError, false);
  const id = r.structuredContent.saved.id;
  const saved = (row()!.data as any).savedMeals[id];
  assertEquals([saved.cookedWeight, saved.servings], [1260, 8]);
  const listed = (await call('list_saved_meals')).structuredContent.saved_meals[0];
  assertEquals(listed.batch.serving_cooked_g, 157.5);
  // 1 porção = 225 g crus, com a anotação do lote (igual ao app).
  const one = (await call('log_saved_meal', { meal_id: id, meal: 'lunch', servings: 1 })).structuredContent;
  assertEquals(one.added[0].grams, 225);
  const entries = (row()!.data as any).entries;
  assertEquals(entries.at(-1).note, '225 g cru · lote Batata airfryer');
  // 157 g prontos somam o mesmo que 224,3 g crus.
  const byWeight = (await call('log_saved_meal', { meal_id: id, meal: 'dinner', cooked_grams: 157 })).structuredContent;
  assertEquals(byWeight.added[0].grams, 224.3);
  // Editar só o peso final mantém os itens e muda os próximos registros.
  await call('save_saved_meal', { meal_id: id, cooked_weight_g: 1200 });
  const edited = (row()!.data as any).savedMeals[id];
  assertEquals([edited.items.length, edited.cookedWeight, edited.servings, edited.name], [1, 1200, 8, 'Batata airfryer']);
  assertEquals((await call('log_saved_meal', { meal_id: id, meal: 'snack', cooked_grams: 150 })).structuredContent.added[0].grams, 225);
  // Prato comum não aceita porções de lote.
  const plain = (await call('save_saved_meal', { name: 'Shake', items: [{ food_id: 'meu-whey', grams: 30 }] })).structuredContent.saved.id;
  assertEquals((await call('log_saved_meal', { meal_id: plain, meal: 'snack', servings: 1 })).isError, true);
});

Deno.test('peso cru × pronto: preparo padrão, fator medido e alimento cadastrado já pronto', async () => {
  const { call, row } = setup(swiftState());
  const preps = (await call('get_food_preparations', { food_id: 'taco-89' })).structuredContent;
  assertEquals(preps.registered_as, 'cru');
  assert(preps.preparations.some((p: any) => p.preparation === 'roasted' && p.factor === 0.7));
  const air = (await call('log_foods', { meal: 'lunch', items: [{ food_id: 'taco-89', grams: 150, preparation: 'roasted' }] })).structuredContent;
  assertEquals(air.added[0].grams, 214.3);
  const e = (row()!.data as any).entries.at(-1);
  assertEquals([e.portion, e.quantity], ['g pronto – airfryer/assado', 150]);
  // Fator medido: pesou 1 kg de acém moído cru e deu 700 g.
  const f = await call('set_cooking_factor', { food_id: 'taco-327', preparation: 'grilled', raw_grams: 1000, cooked_grams: 700 });
  assertEquals(f.structuredContent.factor, 0.7);
  assertEquals((row()!.data as any).cookingFactors['taco-327'], { grilled: 0.7 });
  const beef = (await call('log_foods', { meal: 'lunch', items: [{ food_id: 'taco-327', grams: 150, preparation: 'grilled' }] })).structuredContent;
  assertEquals(Math.round(beef.added[0].grams), 214);
  await call('set_cooking_factor', { food_id: 'taco-327', preparation: 'grilled', factor: 0.5 });
  assertEquals((await call('log_foods', { meal: 'lunch', items: [{ food_id: 'taco-327', grams: 100, preparation: 'grilled' }] })).structuredContent.added[0].grams, 200);
  await call('set_cooking_factor', { food_id: 'taco-327', preparation: 'grilled', reset: true });
  assertEquals((row()!.data as any).cookingFactors, {});
  // Patinho já cadastrado grelhado: pesado grelhado não muda; pesado cru vira 70%.
  assertEquals((await call('log_foods', { meal: 'dinner', items: [{ food_id: 'taco-377', grams: 100, preparation: 'grilled' }] })).structuredContent.added[0].grams, 100);
  assertEquals((await call('log_foods', { meal: 'dinner', items: [{ food_id: 'taco-377', grams: 100, preparation: 'raw' }] })).structuredContent.added[0].grams, 70);
  // Pão não tem preparo.
  assertEquals((await call('log_foods', { meal: 'dinner', items: [{ food_id: 'taco-53', grams: 50, preparation: 'roasted' }] })).isError, true);
});

Deno.test('receita em lote no Expo: peso final, porções, registrar gramas prontos ou porções e editar o peso depois', async () => {
  const { call, row } = setup();
  const r = (await call('save_recipe', { name: 'Batata airfryer', ingredients: [{ food_id: 'taco-89', grams: 1800 }], cooked_weight_g: 1260, servings: 8 })).structuredContent;
  assertEquals([r.saved.servings, r.saved.cooked_weight_g, r.saved.raw_weight_g], [8, 1260, 1800]);
  assertEquals(r.saved.per_portion.grams, 158);
  const raw = (await call('log_foods', { meal: 'lunch', items: [{ food_id: 'taco-89', grams: 224.3 }] })).structuredContent.added[0];
  const cooked = (await call('log_foods', { meal: 'lunch', items: [{ food_id: r.saved.food_id, grams: 157 }] })).structuredContent.added[0];
  assertEquals(cooked.kcal, raw.kcal);
  const portion = (await call('log_foods', { meal: 'dinner', items: [{ food_id: r.saved.food_id, servings: 1 }] })).structuredContent.added[0];
  assertEquals(portion.grams, 158);
  // Editar só o peso final mantém os ingredientes.
  const ed = (await call('save_recipe', { recipe_id: r.saved.id, cooked_weight_g: 1200 })).structuredContent;
  assertEquals([ed.saved.ingredients.length, ed.saved.cooked_weight_g, ed.saved.servings], [1, 1200, 8]);
  assertEquals((row()!.data as any).recipes[r.saved.id].cookedWeightGrams, 1200);
  // Sem peso final: avisa que usa a soma crua.
  const noCooked = (await call('save_recipe', { name: 'Patinho', ingredients: [{ food_id: 'taco-376', grams: 1000 }], servings: 5 })).structuredContent;
  assert(noCooked.saved.warning);
  // Preparo no Expo vira anotação; lote em prato salvo pede receita.
  await call('log_foods', { meal: 'lunch', items: [{ food_id: 'taco-89', grams: 150, preparation: 'roasted' }] });
  assertEquals((row()!.data as any).entries.at(-1).note, '150 g pronto – airfryer/assado');
  assertEquals((await call('save_saved_meal', { name: 'X', items: [{ food_id: 'taco-89', grams: 100 }], cooked_weight_g: 70 })).isError, true);
});

Deno.test('micronutrientes do rótulo cadastrados pelo conector entram no resumo do dia', async () => {
  for (const initial of [expoState(), swiftState()]) {
    const { call } = setup(initial);
    const f = (await call('create_food', { name: 'Leite fortificado', per100g: { kcal: 42, protein: 3, carbs: 5, fat: 1, calcium: 120, vitaminD: 1.5, magnesium: 10, iron: 0.4, potassium: 150 } })).structuredContent;
    assertEquals(f.created.per100g.vitaminD, 1.5);
    await call('log_foods', { meal: 'breakfast', items: [{ food_id: f.created.id, grams: 200 }] });
    const day = (await call('get_diary')).structuredContent.days[0];
    assertEquals(day.micronutrients.calcium, '240 mg');
    assertEquals(day.micronutrients.vitaminD, '3 µg');
    const sum = (await call('get_nutrition_summary', { start_date: '2026-12-18', end_date: '2026-12-18' })).structuredContent;
    assertEquals(sum.daily_averages.calcium.value, 240);
    assertEquals((await call('get_overview')).structuredContent.eaten_today_micronutrients.potassium, '300 mg');
  }
});

Deno.test('whey de reserva nos dois formatos: falta de proteína, dose, configurações, registrar e "Hoje não"', async () => {
  for (const state of [expoState(), swiftState()]) {
    const { call, row } = setup(state as any);
    const g = (await call('get_protein_gap')).structuredContent;
    assertEquals(g.protein_eaten_g, 24);
    assertEquals(g.protein_gap_g, g.protein_target_g - 24);
    // Falta muito mais que 40 g: avisa que o dia ficou muito abaixo e a dose é a máxima.
    assertEquals(g.status, 'far_below');
    assertEquals(g.whey.food_id, 'meu-whey'); // whey da conta antes dos genéricos
    assertEquals(g.suggestion.grams, 45); // 80% de proteína: 45 g = 36 g (60 g passaria de ~40 g)
    assertEquals(g.suggestion.meal, 'supper');
    assertEquals(g.settings, { enabled: true, check_time: '20:00', min_gap_g: 10, food_id: null });
    assertEquals(g.check_due, false); // 12h, só café registrado

    const s = await call('update_settings', { protein_top_up: { food_id: 'generico-whey-isolado', check_time: '11:30', min_gap_g: 12 } });
    assertEquals(s.isError, false);
    assertEquals(s.structuredContent.protein_top_up, { enabled: true, check_time: '11:30', food_id: 'generico-whey-isolado', min_gap_g: 12 });
    assertEquals((row()!.data as any).proteinTopUp, { foodId: 'generico-whey-isolado', checkTime: '11:30', minGapG: 12 });
    assertEquals((await call('update_settings', { protein_top_up: { food_id: 'nao-existe' } })).isError, true);
    assertEquals((await call('get_protein_gap')).structuredContent.check_due, true);

    const l = await call('log_protein_top_up');
    assertEquals(l.isError, false);
    const entry = (row()!.data as any).entries.at(-1);
    assertEquals([entry.meal, entry.foodId, entry.grams, entry.note], ['supper', 'generico-whey-isolado', 45, '1 dose e meia (45 g)']);
    assertEquals(l.structuredContent.day_totals.protein, r1(24 + 0.88 * 45));

    await call('skip_protein_top_up');
    const after = (await call('get_protein_gap')).structuredContent;
    assertEquals([after.dismissed, after.check_due], [true, false]);
    assertEquals((row()!.data as any).proteinTopUp.dismissed, ['2026-12-18']);
  }
});

function r1(n: number) {
  return Math.round(n * 10) / 10;
}

Deno.test('açúcar adicionado: create_food e update_food gravam addedSugars e a busca mostra, nos dois formatos', async () => {
  for (const state of [expoState(), swiftState()]) {
    const { call, row } = setup(state as any);
    const f = (await call('create_food', {
      name: 'Panettone gotas',
      per100g: { kcal: 335, protein: 7, carbs: 51, fat: 11, sugars: 22, addedSugars: 18, saturatedFat: 5.4, calcium: 40 },
    })).structuredContent;
    let saved = (row()!.data as any).customFoods[f.created.id].per100g;
    assertEquals(saved.addedSugars, 18);
    assertEquals(saved.calcium, 40);
    await call('update_food', { food_id: f.created.id, per100g: { addedSugars: 20, iron: 1.1 } });
    saved = (row()!.data as any).customFoods[f.created.id].per100g;
    assertEquals(saved.addedSugars, 20);
    assertEquals(saved.iron, 1.1);
    assertEquals(saved.sugars, 22);
    const hit = (await call('search_foods', { query: 'panettone gotas' })).structuredContent.foods.find((x: any) => x.id === f.created.id);
    assertEquals(hit.per100g.added_sugars, 20);
    assertEquals(hit.per100g.sugars, 22);
    assertEquals(hit.per100g.saturated_fat, 5.4);
  }
});

Deno.test('iPhone: as metas do conector são as do último check-in, como na tela', async () => {
  const st: any = swiftState();
  Object.assign(st.profile, { goal: 'cut', weightKg: 71, bodyFatPct: 22.9, goalWeightKg: 63, weeklyRatePct: 0.75, mealsPerDay: 3, sex: 'male' });
  st.checkIns = [
    { date: '2026-12-10', goal: 'cut', kcal: 1700, tdee: 2150, carbs: 160, protein: 141, fat: 57, bodyFatPct: 23, bodyFatSource: 'measured', trendWeightKg: 70.5, weeklyRatePct: -0.75, weeklyChangeKg: 0, targetWeeklyChangeKg: -0.53, goalReached: false, macroProgram: 'balanced', calibrated: true, loggedDays: 8 },
    { date: '2026-12-17', goal: 'cut', kcal: 1528, tdee: 2108, carbs: 127, protein: 141, fat: 51, avgIntake: 1684, bodyFatPct: 23, bodyFatSource: 'measured', trendWeightKg: 70.27, weeklyRatePct: -0.75, weeklyChangeKg: 0.35, targetWeeklyChangeKg: -0.527, goalReached: false, macroProgram: 'balanced', calibrated: true, loggedDays: 8 },
  ];
  const { call } = setup(st);
  const t = (await call('get_overview')).structuredContent.targets;
  assertEquals([t.kcal, t.protein, t.fat, t.carbs], [1528, 141, 51, 127]);
  assertEquals([t.today.kcal, t.today.carbs], [1528, 127]);
  assertEquals(t.from_check_in.date, '2026-12-17');
  assertEquals((await call('get_diary', { start_date: '2026-12-18', end_date: '2026-12-18' })).structuredContent.days[0].target.kcal, 1528);

  // Mudou o ritmo depois do check-in: recalcula com o gasto do check-in (2108), como Coach.targets.
  const after = (await call('update_profile', { weekly_rate_pct: 0.5 })).structuredContent.targets_after;
  assertEquals(after.tdee, 2108);
  // 2108 − 0,5% × 70,27 kg × 7700 / 7 ≈ 1722 kcal; proteína 2 g × 70,27 = 141 g.
  assert(Math.abs(after.kcal - 1722) <= 2, String(after.kcal));
  assertEquals(after.protein, 141);
});

Deno.test('iPhone sem check-in: metas pelo coach (gasto da fórmula e ritmo do perfil), não pela conta do Expo', async () => {
  const st: any = swiftState();
  Object.assign(st.profile, { goal: 'cut', weightKg: 80, bodyFatPct: 20, weeklyRatePct: 0.5, mealsPerDay: 4 });
  const { call } = setup(st);
  const t = (await call('get_overview')).structuredContent.targets;
  // Katch-McArdle: 370 + 21,6 × 64 = 1752,4 × 1,55 = 2716; tendência 79,8 kg (média das 2 pesagens).
  assertEquals(t.tdee, 2716);
  assertEquals(t.tdeeSource, 'formula');
  // Gordura 30% (programa equilibrado do iPhone), não 25% como no Expo.
  assertEquals(t.fat, Math.round((t.kcal * 0.3) / 9));
  assertEquals(t.kcal, 2716 - Math.round((0.005 * 79.8 * 7700) / 7));
});

Deno.test('sódio nos dois formatos: total, sal, fontes, alimento sem dado e limite em update_settings', async () => {
  for (const state of [expoState(), swiftState()]) {
    const { call, row } = setup(state as any);
    const presunto = (await call('create_food', { name: 'Presunto magro', per100g: { kcal: 94, protein: 14, carbs: 1, fat: 3.5, sodium: 1000 } })).structuredContent.created;
    const semSodio = (await call('create_food', { name: 'Bolinho sem rótulo', per100g: { kcal: 300, protein: 5, carbs: 40, fat: 12 } })).structuredContent.created;
    await call('log_foods', { meal: 'lunch', items: [{ food_id: presunto.id, grams: 200 }, { food_id: semSodio.id, grams: 60 }] });

    const s = (await call('get_sodium')).structuredContent;
    assertEquals(s.limit_mg, 2000);
    const day = s.days[0];
    assert(day.mg >= 2000);
    assertEquals(day.salt_g, r1((day.mg * 2.5) / 1000));
    assertEquals(day.top_sources[0], { food_id: presunto.id, food: 'Presunto magro', mg: 2000, pct: Math.round((2000 / day.mg) * 100) });
    assertEquals(day.foods_without_sodium[0], { food_id: semSodio.id, food: 'Bolinho sem rótulo', grams: 60 });
    assertEquals((await call('get_diary')).structuredContent.days[0].sodium.mg, day.mg);
    assertEquals((await call('get_overview')).structuredContent.sodium_today.limit_mg, 2000);

    const u = await call('update_settings', { sodium_limit_mg: 1500 });
    assertEquals(u.isError, false);
    assertEquals(u.structuredContent.sodium_limit_mg, 1500);
    assertEquals((row()!.data as any).sodiumLimitMg, 1500);
    assertEquals((await call('get_sodium')).structuredContent.days[0].status, 'acima do limite');
    assertEquals((await call('update_settings', { sodium_limit_mg: 200 })).isError, true);

    const week = (await call('get_sodium', { start_date: '2026-12-12', end_date: '2026-12-18' })).structuredContent;
    assertEquals(week.limit_mg, 1500);
    assert(week.days_over_limit >= 1);
  }
});
