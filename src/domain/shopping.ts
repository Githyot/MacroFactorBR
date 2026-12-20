// Lista de compras da semana: a pessoa escolhe os pratos salvos e quantas vezes vai comer cada um,
// e o app soma tudo em peso cru (o que se compra), separado por seção do mercado, com itens para marcar.
// Os preços pagos ficam guardados semana a semana, para ver quanto custou e se as coisas subiram.
//
// O mesmo JSON é usado pelo app Expo, pelo iPhone (apple/HeavyFactorCore/.../Shopping.swift, mesma lógica)
// e pelo conector do Claude. Datas são AAAA-MM-DD (sem hora), para servir aos dois apps.

import { normalizeSearch } from './foods';

export type ShoppingCategory = 'protein' | 'dairy' | 'grains' | 'veg' | 'fruit' | 'pantry' | 'other';
export type ShoppingUnit = 'g' | 'kg' | 'un' | 'ml' | 'L';

export const SHOPPING_CATEGORIES: { key: ShoppingCategory; label: string; emoji: string }[] = [
  { key: 'protein', label: 'Proteínas', emoji: '🥩' },
  { key: 'dairy', label: 'Laticínios', emoji: '🥛' },
  { key: 'grains', label: 'Carboidratos e grãos', emoji: '🍚' },
  { key: 'veg', label: 'Verduras e legumes', emoji: '🥦' },
  { key: 'fruit', label: 'Frutas', emoji: '🍎' },
  { key: 'pantry', label: 'Despensa', emoji: '🧂' },
  { key: 'other', label: 'Outros', emoji: '🛒' },
];
export const SHOPPING_UNITS: ShoppingUnit[] = ['g', 'kg', 'un', 'ml', 'L'];

export type ShoppingListItem = {
  /** Gerados: "gen-<nome>"; avulsos: id novo. */
  id: string;
  name: string;
  amount: number;
  unit: ShoppingUnit;
  category: ShoppingCategory;
  checked: boolean;
  /** Alimentos que somaram neste item (gerados). */
  foodIds?: string[];
  /** Peso pronto somado no plano, quando o item foi convertido para cru. */
  cookedGrams?: number;
  /** Adicionado à mão (fica quando a lista é gerada de novo). */
  manual?: boolean;
  /** Quanto pagou pelo item inteiro nesta semana, em reais. */
  priceBrl?: number;
};

export type ShoppingPlanMeal = { mealId: string; times: number };

/** Lista da semana em andamento. */
export type ShoppingList = {
  startDate: string;
  plan: ShoppingPlanMeal[];
  items: Record<string, ShoppingListItem>;
};

/** Semana concluída, guardada para o histórico de preços. */
export type ShoppingWeek = {
  id: string;
  startDate: string;
  closedAt: string;
  items: ShoppingListItem[];
  totalBrl: number;
};

type MealLike = { id: string; name?: string; items: { foodId: string; grams: number }[] };
type FoodLike = { name: string };

// ---------- nomes, seções e rendimento ----------

const COOKED = /cozid|grelhad|assad|frit|refogad|ensopad|\bpronto\b/;
const NAME_NOISE = /^(cozid|grelhad|assad|frit|refogad|ensopad|cru\b|crua\b|crus\b|cruas\b|\d+ ?min)/;

/** Peso pronto ÷ peso cru, para comprar a quantidade certa do que se come cozido. */
export const SHOPPING_YIELDS: { match: RegExp; factor: number }[] = [
  { match: /\barroz\b/, factor: 2.8 },
  { match: /macarrao|espaguete|massa|talharim|penne|parafuso/, factor: 2.4 },
  { match: /feijao|lentilha|grao de bico|ervilha seca/, factor: 2.5 },
  { match: /quinoa/, factor: 2.7 },
  { match: /frango|galinha|\bperu\b|sobrecoxa|coxa/, factor: 0.75 },
  { match: /carne|patinho|alcatra|contra file|file mignon|maminha|picanha|acem|coxao|musculo|bovin|fraldinha/, factor: 0.65 },
  { match: /porco|suin|lombo|pernil|bisteca/, factor: 0.7 },
  { match: /peixe|tilapia|salmao|merluza|pescada|atum|sardinha|bacalhau|cacao|corvina|truta/, factor: 0.8 },
  { match: /batata|mandioca|aipim|macaxeira|inhame|\bcara\b/, factor: 0.95 },
];

const CATEGORY_RULES: [ShoppingCategory, RegExp][] = [
  ['pantry', /^(azeite|oleo|sal|acucar|adocante|mel|vinagre|molho|tempero|cafe|cha|creatina|fermento|alho|cebola|limao|colorau|pimenta do reino|oregano|ketchup|mostarda|maionese|caldo)\b/],
  ['dairy', /^(leite|iogurte|queijo|requeijao|ricota|manteiga|creme de leite|coalhada|kefir|cottage|nata)\b/],
  ['protein', /^(frango|carne|patinho|alcatra|acem|file|coxao|musculo|picanha|maminha|fraldinha|peito de peru|peru|presunto|peixe|sardinha|atum|tilapia|salmao|merluza|pescada|bacalhau|camarao|ovo|ovos|whey|proteina|porco|lombo|pernil|bisteca|linguica|figado|hamburguer|tofu)\b|whey|proteina/],
  ['fruit', /^(maca|banana|uva|laranja|mamao|manga|abacaxi|morango|melancia|melao|pera|abacate|kiwi|goiaba|tangerina|mexerica|acai|ameixa|pessego|caqui|maracuja|coco|cereja|framboesa|mirtilo|amora|jabuticaba|caju|pitanga|acerola|figo|lichia|carambola|graviola|pinha|fruta)\b/],
  ['veg', /^(alface|tomate|brocolis|cenoura|espinafre|couve|repolho|abobrinha|abobora|pepino|beterraba|chuchu|vagem|pimentao|berinjela|quiabo|rucula|agriao|cheiro verde|salsa|cebolinha|coentro|acelga|almeirao|jilo|maxixe|palmito|cogumelo|champignon|rabanete|nabo|aspargo|ervilha|milho verde|salada|legume|verdura)\b/],
  ['grains', /^(arroz|feijao|batata|mandioca|aipim|macaxeira|inhame|cara|aveia|pao|macarrao|cuscuz|tapioca|milho|quinoa|lentilha|grao de bico|granola|farinha|farofa|biscoito|bolacha|torrada|linhaca|chia|gergelim|castanha|amendoim|nozes|amendoa|pasta de amendoim|cereal|polvilho|goma|wrap|rap10)\b/],
];

/** Seção do mercado pelo nome do alimento. */
export function shoppingCategory(name: string): ShoppingCategory {
  const n = normalizeSearch(name);
  for (const [cat, re] of CATEGORY_RULES) if (re.test(n)) return cat;
  return 'other';
}

/** Fator pronto ÷ cru quando o alimento do prato é cozido (arroz cozido, frango grelhado…). */
export function cookedYield(name: string): number | undefined {
  const n = normalizeSearch(name);
  // Ovo cozido pesa o mesmo que cru ("de galinha" não é frango).
  if (!COOKED.test(n) || /^ovos?\b/.test(n)) return undefined;
  return SHOPPING_YIELDS.find((y) => y.match.test(n))?.factor;
}

/** Nome do que se compra: tira "cozido", "grelhado", "cru" e afins ("Frango, peito, sem pele, grelhado" → "Frango, peito, sem pele"). */
export function purchaseName(name: string): string {
  const parts = name
    .split(',')
    .map((p) => p.trim())
    .filter((p) => p && !NAME_NOISE.test(normalizeSearch(p)));
  const out = parts.length ? parts.join(', ') : name.trim();
  return out.charAt(0).toUpperCase() + out.slice(1);
}

/** Chave estável para juntar o mesmo item entre semanas (id dos gerados e histórico de preços). */
export function shoppingKey(name: string): string {
  return normalizeSearch(name).replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
}

function isLiquid(n: string): boolean {
  return /^(leite|suco|bebida|agua|refrigerante|kefir|iogurte liquido|cha gelado|achocolatado liquido)\b/.test(n) && !/em po|condensad|creme de leite|doce de/.test(n);
}

const ceilTo = (v: number, step: number) => Math.round(Math.ceil(v / step - 1e-9) * step * 1000) / 1000;

/** Quantidade para comprar a partir do peso cru em gramas. */
export function purchaseAmount(name: string, rawGrams: number): { amount: number; unit: ShoppingUnit } {
  const n = normalizeSearch(name);
  if (/^ovos?\b/.test(n)) return { amount: Math.max(1, Math.ceil(rawGrams / (/codorna/.test(n) ? 10 : 50) - 1e-9)), unit: 'un' };
  if (isLiquid(n)) return rawGrams >= 1000 ? { amount: ceilTo(rawGrams / 1000, 0.5), unit: 'L' } : { amount: ceilTo(rawGrams, 50), unit: 'ml' };
  return rawGrams >= 1000 ? { amount: ceilTo(rawGrams / 1000, 0.1), unit: 'kg' } : { amount: ceilTo(rawGrams, 10), unit: 'g' };
}

// ---------- montar a lista ----------

/** Itens da semana: soma os pratos × vezes, converte o que é cozido para cru e junta pelo nome de compra. */
export function buildShoppingItems(plan: ShoppingPlanMeal[], meals: MealLike[], foods: Record<string, FoodLike>): ShoppingListItem[] {
  const byId = new Map(meals.map((m) => [m.id, m]));
  const groups = new Map<string, { name: string; raw: number; cooked: number; converted: boolean; foodIds: string[] }>();
  for (const p of plan) {
    const meal = byId.get(p.mealId);
    const times = Math.max(0, Math.round(p.times));
    if (!meal || times === 0) continue;
    for (const it of meal.items) {
      const food = foods[it.foodId];
      if (!food || !(it.grams > 0)) continue;
      const grams = it.grams * times;
      const factor = cookedYield(food.name);
      const name = purchaseName(food.name);
      const key = shoppingKey(name);
      const g = groups.get(key) ?? { name, raw: 0, cooked: 0, converted: false, foodIds: [] };
      g.raw += factor ? grams / factor : grams;
      if (factor) {
        g.cooked += grams;
        g.converted = true;
      }
      if (!g.foodIds.includes(it.foodId)) g.foodIds.push(it.foodId);
      groups.set(key, g);
    }
  }
  return [...groups.entries()]
    .map(([key, g]) => ({
      id: `gen-${key}`,
      name: g.name,
      ...purchaseAmount(g.name, g.raw),
      category: shoppingCategory(g.name),
      checked: false,
      foodIds: g.foodIds,
      ...(g.converted ? { cookedGrams: Math.round(g.cooked) } : {}),
    }))
    .sort(compareItems);
}

/** Gera a lista de novo pelo plano: os itens à mão ficam; marcados e preços seguem nos itens que continuam. */
export function regenerateList(
  prev: ShoppingList | undefined,
  plan: ShoppingPlanMeal[],
  meals: MealLike[],
  foods: Record<string, FoodLike>,
  startDate: string,
): ShoppingList {
  const cleanPlan = plan.filter((p) => p.times > 0).map((p) => ({ mealId: p.mealId, times: Math.round(p.times) }));
  const items: Record<string, ShoppingListItem> = {};
  for (const it of Object.values(prev?.items ?? {})) if (it.manual) items[it.id] = it;
  for (const it of buildShoppingItems(cleanPlan, meals, foods)) {
    const old = prev?.items[it.id];
    items[it.id] = old && !old.manual ? { ...it, checked: old.checked, ...(old.priceBrl !== undefined ? { priceBrl: old.priceBrl } : {}) } : it;
  }
  return { startDate: prev?.startDate ?? startDate, plan: cleanPlan, items };
}

export function compareItems(a: ShoppingListItem, b: ShoppingListItem): number {
  const ca = SHOPPING_CATEGORIES.findIndex((c) => c.key === a.category);
  const cb = SHOPPING_CATEGORIES.findIndex((c) => c.key === b.category);
  return ca !== cb ? ca - cb : a.name.localeCompare(b.name, 'pt-BR');
}

/** Itens por seção do mercado, na ordem das seções. */
export function groupedItems(list: ShoppingList | undefined): { category: (typeof SHOPPING_CATEGORIES)[number]; items: ShoppingListItem[] }[] {
  const all = Object.values(list?.items ?? {}).sort(compareItems);
  return SHOPPING_CATEGORIES.map((category) => ({ category, items: all.filter((i) => i.category === category.key) })).filter((g) => g.items.length > 0);
}

// ---------- preços ----------

export function formatAmount(amount: number, unit: ShoppingUnit): string {
  return `${String(Math.round(amount * 100) / 100).replace('.', ',')} ${unit}`;
}

export function formatBrl(v: number): string {
  const [i, d] = (Math.round(v * 100) / 100).toFixed(2).split('.');
  return `R$ ${i.replace(/\B(?=(\d{3})+(?!\d))/g, '.')},${d}`;
}

/** Preço por kg, litro ou unidade. */
export function unitPrice(item: Pick<ShoppingListItem, 'amount' | 'unit' | 'priceBrl'>): { value: number; per: 'kg' | 'L' | 'un' } | undefined {
  if (item.priceBrl === undefined || !(item.priceBrl > 0) || !(item.amount > 0)) return undefined;
  const base = item.unit === 'g' ? item.amount / 1000 : item.unit === 'ml' ? item.amount / 1000 : item.amount;
  const per = item.unit === 'g' || item.unit === 'kg' ? 'kg' : item.unit === 'ml' || item.unit === 'L' ? 'L' : 'un';
  return { value: Math.round((item.priceBrl / base) * 100) / 100, per };
}

export function listTotal(items: ShoppingListItem[] | Record<string, ShoppingListItem>): number {
  const arr = Array.isArray(items) ? items : Object.values(items);
  return Math.round(arr.reduce((s, i) => s + (i.priceBrl && i.priceBrl > 0 ? i.priceBrl : 0), 0) * 100) / 100;
}

/** Preços pagos por este item nas semanas guardadas (mais antigo primeiro). */
export function priceHistory(history: ShoppingWeek[], name: string): { date: string; priceBrl: number; unitPrice: { value: number; per: 'kg' | 'L' | 'un' } }[] {
  const key = shoppingKey(name);
  const out: { date: string; priceBrl: number; unitPrice: { value: number; per: 'kg' | 'L' | 'un' } }[] = [];
  for (const w of [...history].sort((a, b) => a.startDate.localeCompare(b.startDate))) {
    const it = w.items.find((i) => shoppingKey(i.name) === key);
    const up = it ? unitPrice(it) : undefined;
    if (it && up) out.push({ date: w.startDate, priceBrl: it.priceBrl!, unitPrice: up });
  }
  return out;
}

/** Variação do preço por kg/L/un em relação à última semana em que o item teve preço (em %). */
export function priceChange(history: ShoppingWeek[], item: ShoppingListItem): { previous: number; changePct: number; per: 'kg' | 'L' | 'un' } | undefined {
  const now = unitPrice(item);
  if (!now) return undefined;
  const past = priceHistory(history, item.name).filter((p) => p.unitPrice.per === now.per);
  const last = past[past.length - 1];
  if (!last || !(last.unitPrice.value > 0)) return undefined;
  return { previous: last.unitPrice.value, changePct: Math.round(((now.value - last.unitPrice.value) / last.unitPrice.value) * 1000) / 10, per: now.per };
}

/** Conclui a compra: guarda a semana no histórico e deixa a lista vazia, com o mesmo plano, para a próxima. */
export function closeWeek(list: ShoppingList, closedAt: string, id: string): { week: ShoppingWeek; next: ShoppingList } {
  const items = Object.values(list.items).sort(compareItems);
  return {
    week: { id, startDate: list.startDate, closedAt, items, totalBrl: listTotal(items) },
    next: { startDate: closedAt, plan: list.plan, items: {} },
  };
}
