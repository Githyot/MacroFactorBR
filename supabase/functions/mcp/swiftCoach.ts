// Metas do app de iPhone (Swift), iguais às da tela. O iPhone não usa computeTargets do app Expo: ele tem o
// coach semanal no estilo MacroFactor (apple/HeavyFactorCore/Sources/HeavyFactorCore/Coaching.swift e a
// propriedade `targets` de apple/HeavyFactor/Store/AppStore.swift):
// - depois de um check-in, as metas são as do último check-in (recalculadas na hora só se o objetivo, o ritmo,
//   a proteína ou o programa de macros mudaram depois dele);
// - antes do primeiro check-in, seguem o gasto atual (fórmula, ou o gasto que aprende com diário e peso) e o
//   ritmo do perfil.
// Mudou a conta no Swift? Mude aqui também e rode `npm run mcp:test`.

// deno-lint-ignore no-explicit-any
type Json = any;

export type SwiftTargets = {
  tdee: number;
  tdeeSource: 'formula' | 'adaptive' | 'checkIn';
  kcal: number;
  protein: number;
  fat: number;
  carbs: number;
  proteinPerMeal: number;
};

export type SwiftExpenditure = {
  tdee: number;
  formulaTdee: number;
  loggedDays: number;
  weighIns: number;
  avgIntake?: number;
  weeklyChangeKg: number;
  updatedDays: number;
};

const KCAL_PER_KG = 7700;
const CUT_WEEKLY_LOSS_PCT = 0.75;
const KCAL_FLOOR = 1200;
const ACTIVITY: Record<string, number> = { sedentary: 1.2, light: 1.375, moderate: 1.55, high: 1.725, athlete: 1.9 };
const MONTHLY_GAIN_PCT: Record<string, number> = { beginner: 1.25, intermediate: 0.75, advanced: 0.375 };
const FAT_SHARE: Record<string, number> = { balanced: 0.3, lowFat: 0.2, lowCarb: 0.4 };
const RATE_RANGE: Record<string, [number, number]> = { bulk: [0.05, 0.5], cut: [0.1, 1.25], recomp: [0, 0] };

const round = (n: number) => Math.round(n);
const dayNum = (key: string) => Math.floor(Date.parse(`${key.slice(0, 10)}T00:00:00Z`) / 86400000);
const dayKey = (n: number) => new Date(n * 86400000).toISOString().slice(0, 10);

/** Peso de tendência (WeightMath.trend). */
function trend(entries: Json[], alpha = 0.1, resetAfterDays = 21): { date: string; kg: number }[] {
  const out: { date: string; kg: number }[] = [];
  let t: number | undefined;
  let last: number | undefined;
  let n = 0;
  for (const e of [...entries].sort((a, b) => String(a.date).localeCompare(String(b.date)))) {
    const day = dayNum(e.date);
    const gap = last === undefined ? Infinity : day - last;
    if (t === undefined || gap > resetAfterDays) {
      t = e.kg;
      n = 1;
    } else {
      n++;
      const perDay = 1 - Math.pow(1 - alpha, Math.max(1, gap));
      t = t + Math.max(perDay, 1 / n) * (e.kg - t);
    }
    last = day;
    out.push({ date: String(e.date).slice(0, 10), kg: t! });
  }
  return out;
}

function age(birthDate: string, today: string): number {
  const [by, bm, bd] = birthDate.slice(0, 10).split('-').map(Number);
  const [ty, tm, td] = today.split('-').map(Number);
  return ty - by - (tm < bm || (tm === bm && td < bd) ? 1 : 0);
}

/** TargetsMath.formulaTdee: Katch-McArdle com % de gordura, senão Mifflin-St Jeor, vezes o fator de atividade. */
export function formulaTdee(p: Json, today: string): number {
  const bf = p.bodyFatPct;
  let bmr: number;
  if (bf && bf > 0 && bf < 70) {
    bmr = 370 + 21.6 * p.weightKg * (1 - bf / 100);
  } else {
    const base = 10 * p.weightKg + 6.25 * p.heightCm - 5 * age(String(p.birthDate), today);
    bmr = p.sex === 'male' ? base + 5 : base - 161;
  }
  return bmr * (ACTIVITY[p.activity] ?? 1.55);
}

function slope(pts: [number, number][]): number {
  if (pts.length < 2) return 0;
  const mx = pts.reduce((s, p) => s + p[0], 0) / pts.length;
  const my = pts.reduce((s, p) => s + p[1], 0) / pts.length;
  let num = 0;
  let den = 0;
  for (const [x, y] of pts) {
    num += (x - mx) * (y - my);
    den += (x - mx) ** 2;
  }
  return den === 0 ? 0 : num / den;
}

/** Expenditure.estimate: começa na fórmula e anda 4% por dia da diferença para o observado (máx. 15 kcal/dia). */
export function estimateExpenditure(
  weights: Json[],
  intakeByDate: Record<string, number>,
  today: string,
  startTdee: number,
  seed: Record<string, number> = {},
): SwiftExpenditure {
  const WINDOW = 21;
  const end = dayNum(today);
  const dataDays = [...weights.map((w) => dayNum(w.date)), ...Object.keys(intakeByDate).map(dayNum), ...Object.keys(seed).map(dayNum)];
  const start = Math.max(Math.min(dataDays.length ? Math.min(...dataDays) : end, end), end - 730);

  // Tendência por dia; dias sem pesagem repetem a última.
  const byDay = new Map(trend(weights).map((w) => [dayNum(w.date), w.kg]));
  const trendOn = new Map<number, number>();
  if (byDay.size) {
    let t: number | undefined;
    for (let d = Math.min(...byDay.keys()); d <= end; d++) {
      if (byDay.has(d)) t = byDay.get(d);
      if (d >= start - WINDOW && t !== undefined) trendOn.set(d, t);
    }
  }
  const intake = new Map<number, number>();
  for (const [k, v] of Object.entries(intakeByDate)) if (v >= 800 && !intake.has(dayNum(k))) intake.set(dayNum(k), v);
  const weighDays = new Set(weights.map((w) => dayNum(w.date)));

  const range = (a: number, b: number) => Array.from({ length: Math.max(0, b - a + 1) }, (_, i) => a + i);
  let e = startTdee;
  let updatedDays = 0;
  for (let d = start; d <= end; d++) {
    const window = range(d - WINDOW + 1, d);
    const logged = window.filter((x) => intake.has(x));
    const loggedWeek = range(d - 6, d).filter((x) => intake.has(x)).length;
    const weighIns = window.filter((x) => weighDays.has(x)).length;
    const seeded = seed[dayKey(d)];
    if (seeded !== undefined) {
      e = seeded;
      updatedDays++;
    } else if (logged.length >= 7 && loggedWeek >= 4 && weighIns >= 3) {
      const pts = window.filter((x) => trendOn.has(x)).map((x) => [x, trendOn.get(x)!] as [number, number]);
      const avg = logged.reduce((s, x) => s + intake.get(x)!, 0) / logged.length;
      const observed = avg - slope(pts) * KCAL_PER_KG;
      e += Math.min(Math.max(0.04 * (observed - e), -15), 15);
      updatedDays++;
    }
  }
  const window = range(end - WINDOW + 1, end);
  const logged = window.filter((x) => intake.has(x));
  const pts = window.filter((x) => trendOn.has(x)).map((x) => [x, trendOn.get(x)!] as [number, number]);
  return {
    tdee: round(e),
    formulaTdee: round(startTdee),
    loggedDays: logged.length,
    weighIns: window.filter((x) => weighDays.has(x)).length,
    avgIntake: logged.length ? round(logged.reduce((s, x) => s + intake.get(x)!, 0) / logged.length) : undefined,
    weeklyChangeKg: slope(pts) * 7,
    updatedDays,
  };
}

/** Coach.rate: ritmo em % do peso por semana, com sinal; no peso alvo vira manutenção. */
export function rate(p: Json, weightKg: number): { pct: number; goalReached: boolean } {
  const goalKg = p.goalWeightKg;
  if (goalKg && goalKg > 0) {
    if (p.goal === 'bulk' && weightKg >= goalKg) return { pct: 0, goalReached: true };
    if (p.goal === 'cut' && weightKg <= goalKg) return { pct: 0, goalReached: true };
  }
  const [lo, hi] = RATE_RANGE[p.goal] ?? [0, 0];
  const recommended = p.goal === 'bulk' ? (MONTHLY_GAIN_PCT[p.trainingLevel] ?? 0.75) / (30 / 7) : p.goal === 'cut' ? CUT_WEEKLY_LOSS_PCT : 0;
  const magnitude = p.weeklyRatePct !== undefined && p.weeklyRatePct !== null ? Math.min(Math.max(p.weeklyRatePct, lo), hi) : recommended;
  let pct = p.goal === 'cut' ? -magnitude : p.goal === 'bulk' ? magnitude : 0;
  if (goalKg && goalKg > 0 && weightKg > 0 && pct !== 0) {
    const remaining = ((goalKg - weightKg) / weightKg) * 100;
    if (Math.abs(remaining) < Math.abs(pct)) pct = remaining;
  }
  return { pct, goalReached: false };
}

function proteinBasisKg(weightKg: number, bodyFatPct: number | undefined, sex: string): number {
  if (!bodyFatPct || bodyFatPct <= 0 || bodyFatPct >= 70) return weightKg;
  const reference = sex === 'male' ? 0.25 : 0.35;
  return Math.min(weightKg, (weightKg * (1 - bodyFatPct / 100)) / (1 - reference));
}

/** Coach.macros: proteína primeiro, gordura pelo programa (mín. 0,6 g/kg), o resto em carboidrato. */
function macros(kcal: number, p: Json, weightKg: number, bodyFatPct: number | undefined) {
  const program = p.macroProgram ?? 'balanced';
  const protein = p.proteinPerKg * proteinBasisKg(weightKg, bodyFatPct, p.sex);
  const fatFloor = 0.6 * weightKg;
  let fat = Math.max((kcal * (FAT_SHARE[program] ?? 0.3)) / 9, fatFloor);
  let carbs = (kcal - protein * 4 - fat * 9) / 4;
  if (program === 'lowCarb') {
    const cap = (kcal * 0.3) / 4;
    if (carbs > cap) {
      fat += ((carbs - cap) * 4) / 9;
      carbs = cap;
    }
  }
  if (carbs < 0) {
    fat = Math.max(fatFloor, (kcal - protein * 4) / 9);
    carbs = 0;
  }
  return { protein, fat, carbs };
}

function kcalFor(tdee: number, ratePct: number, weightKg: number): number {
  let delta = (((ratePct / 100) * weightKg) * KCAL_PER_KG) / 7;
  delta = Math.min(Math.max(delta, -tdee * 0.3), tdee * 0.2);
  return Math.max(tdee + delta, KCAL_FLOOR);
}

function build(tdee: number, source: SwiftTargets['tdeeSource'], m: { protein: number; fat: number; carbs: number }, meals: number): SwiftTargets {
  return {
    tdee,
    tdeeSource: source,
    kcal: round(m.protein * 4 + m.fat * 9 + m.carbs * 4),
    protein: round(m.protein),
    fat: round(m.fat),
    carbs: round(m.carbs),
    proteinPerMeal: round(m.protein / Math.max(1, meals)),
  };
}

/** Coach.targets: metas do último check-in. */
export function targetsFromCheckIn(p: Json, c: Json): SwiftTargets {
  const { pct } = rate(p, c.trendWeightKg);
  const program = p.macroProgram ?? 'balanced';
  const sameEnergy = p.goal === c.goal && Math.abs(pct - c.weeklyRatePct) < 0.001;
  const kcal = sameEnergy ? c.kcal : kcalFor(c.tdee, pct, c.trendWeightKg);
  const m = macros(kcal, p, c.trendWeightKg, c.bodyFatPct ?? undefined);
  if (sameEnergy && program === (c.macroProgram ?? 'balanced') && round(m.protein) === c.protein) {
    return { tdee: c.tdee, tdeeSource: 'checkIn', kcal: c.kcal, protein: c.protein, fat: c.fat, carbs: c.carbs, proteinPerMeal: round(c.protein / Math.max(1, p.mealsPerDay)) };
  }
  return build(c.tdee, 'checkIn', m, p.mealsPerDay);
}

/** % de gordura de agora (Coach.estimateBodyFat). */
function bodyFatNow(state: Json, p: Json, trendKg: number, previous: Json | undefined, today: string): number | undefined {
  const now = dayNum(today);
  const valid = ((state.bodyFatLog ?? []) as Json[]).filter((r) => r.pct >= 3 && r.pct <= 60 && dayNum(r.date) <= now);
  const recent = valid.filter((r) => now - dayNum(r.date) < 14).map((r) => r.pct as number).sort((a, b) => a - b);
  if (recent.length) {
    const h = Math.floor(recent.length / 2);
    return recent.length % 2 ? recent[h] : (recent[h - 1] + recent[h]) / 2;
  }
  const project = (bf: number, from: number, to: number) => {
    if (from <= 0 || to <= 0) return bf;
    const fat = (from * bf) / 100;
    const share = Math.min(Math.max(Math.max(fat, 1) / (Math.max(fat, 1) + 10.4), 0.2), 0.95);
    const newFat = Math.max(0.5, fat + (to - from) * share);
    return Math.min(Math.max((newFat / to) * 100, 3), 60);
  };
  if (previous?.bodyFatPct) return project(previous.bodyFatPct, previous.trendWeightKg, trendKg);
  const last = [...valid].sort((a, b) => String(a.date).localeCompare(String(b.date))).at(-1);
  if (last) {
    const from = trend(((state.weights ?? []) as Json[]).filter((w) => w.date <= last.date)).at(-1)?.kg ?? trendKg;
    return project(last.pct, from, trendKg);
  }
  const bf = p.bodyFatPct;
  return bf && bf > 0 && bf < 70 ? bf : undefined;
}

/**
 * Metas do iPhone como a tela mostra (AppStore.targets).
 * @param intakeByDate kcal por dia registrado no diário (sem os dias importados).
 */
export function swiftTargets(state: Json, p: Json, intakeByDate: Record<string, number>, today: string) {
  const checkIns = ((state.checkIns ?? []) as Json[]).filter((c) => c && typeof c.date === 'string');
  const last = checkIns.reduce<Json | undefined>((a, c) => (!a || c.date > a.date ? c : a), undefined);

  const intake: Record<string, number> = { ...intakeByDate };
  // Dias importados do MacroFactor valem onde o diário daqui está vazio.
  for (const [d, n] of Object.entries((state.importedIntake ?? {}) as Record<string, Json>)) {
    if (intake[d] === undefined) intake[d] = Number(n?.kcal ?? 0);
  }
  const formula = formulaTdee(p, today);
  const expenditure: SwiftExpenditure = state.expenditureDynamic === false
    ? { tdee: round(formula), formulaTdee: round(formula), loggedDays: 0, weighIns: 0, weeklyChangeKg: 0, updatedDays: 0 }
    : estimateExpenditure(state.weights ?? [], intake, today, formula, state.importedExpenditure ?? {});

  if (last) return { targets: targetsFromCheckIn(p, last), expenditure, checkIn: last };

  const trendKg = trend(state.weights ?? []).at(-1)?.kg ?? p.weightKg;
  const bf = bodyFatNow(state, p, trendKg, undefined, today);
  const { pct } = rate(p, trendKg);
  const m = macros(kcalFor(expenditure.tdee, pct, trendKg), p, trendKg, bf);
  return { targets: build(expenditure.tdee, expenditure.updatedDays > 0 ? 'adaptive' : 'formula', m, p.mealsPerDay), expenditure, checkIn: undefined };
}

const fmt = (n: number, digits = 1) => n.toLocaleString('pt-BR', { maximumFractionDigits: digits });

/** Explicação curta, no tom da tela Estratégia do iPhone. */
export function explainSwiftTargets(p: Json, r: ReturnType<typeof swiftTargets>): string[] {
  const t = r.targets;
  const lines: string[] = [];
  const c = r.checkIn;
  if (c) {
    const [y, m, d] = String(c.date).split('-');
    lines.push(`Metas do check-in semanal de ${d}/${m}/${y}: ficam fixas até o próximo check-in, como na tela do app.`);
    lines.push(`Gasto diário no check-in: ${c.tdee} kcal${c.avgIntake ? ` (média de ${c.avgIntake} kcal comidas em ${c.loggedDays} dias e a tendência do peso)` : ''}. Peso de tendência: ${fmt(c.trendWeightKg)} kg.`);
  } else if (t.tdeeSource === 'adaptive') {
    lines.push(`Gasto diário: ${t.tdee} kcal, aprendido pelo diário e pelo peso. O primeiro check-in semanal fixa as metas da semana.`);
  } else {
    lines.push(`Gasto diário: ${t.tdee} kcal pela fórmula (taxa basal × fator de atividade). Registre diário e peso para o app aprender o seu gasto.`);
  }
  const weight = c?.trendWeightKg ?? p.weightKg;
  const { pct, goalReached } = rate(p, weight);
  if (goalReached) lines.push('Você chegou ao peso alvo: calorias de manutenção.');
  else if (pct === 0) lines.push('Objetivo de manutenção/recomposição: calorias iguais ao gasto.');
  else {
    const grams = Math.abs(round((pct / 100) * weight * 1000));
    lines.push(`${pct > 0 ? 'Superávit' : 'Déficit'} de ${Math.abs(t.kcal - t.tdee)} kcal para ${pct > 0 ? 'ganhar' : 'perder'} ${fmt(Math.abs(pct), 2)}% do peso por semana (cerca de ${grams} g)${p.goalWeightKg ? ` até ${fmt(p.goalWeightKg)} kg` : ''}.`);
  }
  const program = p.macroProgram ?? 'balanced';
  const label = { balanced: 'equilibrado', lowFat: 'pouca gordura', lowCarb: 'pouco carboidrato' }[program as string] ?? program;
  lines.push(`Proteína: ${t.protein} g primeiro. Gordura: ${t.fat} g (programa ${label}, mínimo 0,6 g/kg). Carboidrato: o resto, ${t.carbs} g.`);
  return lines;
}
