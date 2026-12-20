// Gera src/data/tacoFull.ts a partir dos CSVs da TACO 4ª ed. (NEPA/Unicamp),
// na versão estruturada do projeto github.com/raulfdm/taco-api (MIT).
// Uso: node scripts/import-taco.mjs

import fs from 'node:fs';
import path from 'node:path';

const dir = path.join(path.dirname(new URL(import.meta.url).pathname), 'taco-csv');

function parseCsv(file) {
  const text = fs.readFileSync(path.join(dir, file), 'utf8').trim();
  const rows = [];
  for (const line of text.split(/\r?\n/)) {
    const cells = [];
    let cur = '';
    let quoted = false;
    for (const ch of line) {
      if (ch === '"') quoted = !quoted;
      else if (ch === ',' && !quoted) {
        cells.push(cur);
        cur = '';
      } else cur += ch;
    }
    cells.push(cur);
    rows.push(cells);
  }
  const [header, ...body] = rows;
  return body.map((r) => Object.fromEntries(header.map((h, i) => [h, r[i]])));
}

const num = (v) => {
  if (v === undefined || v === '') return undefined;
  const n = Number(v);
  return Number.isFinite(n) ? n : undefined;
};

const foods = parseCsv('food.csv');
const categories = Object.fromEntries(parseCsv('categories.csv').map((c) => [c.id, c.name]));
const nutrients = Object.fromEntries(parseCsv('nutrients.csv').map((n) => [n.foodId, n]));
const fats = Object.fromEntries(parseCsv('fatty-acids.csv').map((n) => [n.foodId, n]));
const aminos = Object.fromEntries(parseCsv('amino-acids.csv').map((n) => [n.foodId, n]));

const MAP = {
  kcal: 'kcal',
  protein: 'protein',
  carbohydrates: 'carbs',
  lipids: 'fat',
  dietaryFiber: 'fiber',
  cholesterol: 'cholesterol',
  sodium: 'sodium',
  calcium: 'calcium',
  iron: 'iron',
  potassium: 'potassium',
  magnesium: 'magnesium',
  zinc: 'zinc',
  vitaminC: 'vitaminC',
  rae: 'vitaminA',
  phosphorus: 'phosphorus',
  copper: 'copper',
  manganese: 'manganese',
  thiamin: 'thiamin',
  riboflavin: 'riboflavin',
  niacin: 'niacin',
  pyridoxine: 'vitaminB6',
};

// Soma ácidos graxos da TACO (g por 100 g); undefined se nenhum foi analisado.
const sumOf = (row, cols) => {
  const vals = cols.map((c) => num(row?.[c])).filter((v) => v !== undefined);
  return vals.length ? Math.round(vals.reduce((a, b) => a + b, 0) * 1000) / 1000 : undefined;
};

const out = foods.map((f) => {
  const n = nutrients[f.id] ?? {};
  const per100g = {};
  for (const [src, key] of Object.entries(MAP)) {
    const v = num(n[src]);
    if (v !== undefined) per100g[key] = v;
  }
  const sat = num(fats[f.id]?.saturated);
  if (sat !== undefined) per100g.saturatedFat = sat;
  // Ômega-3: ALA (18:3n3) + EPA (20:5) + DPA (22:5) + DHA (22:6); ômega-6: linoleico (18:2n6) + araquidônico (20:4).
  const fa = fats[f.id];
  const o3 = sumOf(fa, ['18:3n3', '20:5', '22:5', '22:6']);
  if (o3 !== undefined) per100g.omega3 = o3;
  const epaDha = sumOf(fa, ['20:5', '22:6']);
  if (epaDha !== undefined) per100g.epaDha = epaDha;
  const o6 = sumOf(fa, ['18:2n6', '20:4']);
  if (o6 !== undefined) per100g.omega6 = o6;
  const leu = num(aminos[f.id]?.leucine);
  if (leu !== undefined) per100g.leucine = leu;
  return { id: `taco-${f.id}`, name: f.name, category: categories[f.categoryId], per100g };
});

const banner = `// Gerado por scripts/import-taco.mjs. Não edite à mão.
// Fonte: Tabela Brasileira de Composição de Alimentos (TACO), 4ª ed., NEPA/Unicamp, 2011.
`;
fs.writeFileSync(
  path.join(dir, '..', '..', 'src', 'data', 'tacoFull.ts'),
  `${banner}\nimport { Nutrients } from '../domain/nutrients';\n\nexport type TacoRow = { id: string; name: string; category: string; per100g: Nutrients };\n\nexport const TACO_ROWS: TacoRow[] = ${JSON.stringify(out)};\n`,
);
console.log(`${out.length} alimentos`);
