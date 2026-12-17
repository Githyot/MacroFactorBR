// Gera apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/taco.json a partir da base do app TypeScript.
// Uso (na raiz do repositório): npx tsx scripts/export-taco-swift.ts
import { writeFileSync } from 'node:fs';
import { TACO_FOODS } from '../src/data/taco';

const out = TACO_FOODS.map(({ createdAt: _c, ...f }) => f);
writeFileSync(
  new URL('../apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/taco.json', import.meta.url),
  JSON.stringify(out),
);
console.log(`${out.length} alimentos exportados`);
