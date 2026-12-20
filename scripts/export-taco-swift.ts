// Gera os dados embutidos do app de iPhone (apple/HeavyFactorCore/.../Resources) a partir das bases do app
// TypeScript, para as duas versões usarem os mesmos alimentos, exercícios, programas e suplementos.
// Uso (na raiz do repositório): npx tsx scripts/export-taco-swift.ts
import { writeFileSync } from 'node:fs';
import { FOOD_TIPS } from '../src/data/foodTips';
import { TACO_FOODS } from '../src/data/taco';
import { SUPPLEMENT_PRESETS } from '../src/domain/supplements';
import { EXERCISES } from '../src/domain/workout/exercises';
import { exerciseFrames } from '../src/domain/workout/media';
import { PROGRAMS } from '../src/domain/workout/programs';

const dir = new URL('../apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/', import.meta.url);
const write = (name: string, data: unknown) => writeFileSync(new URL(name, dir), JSON.stringify(data));

write('taco.json', TACO_FOODS.map(({ createdAt: _c, ...f }) => f));
write('exercises.json', EXERCISES.map((e) => ({ ...e, frames: exerciseFrames(e.id) })));
write('programs.json', PROGRAMS);
write('supplement-presets.json', SUPPLEMENT_PRESETS);
write('food-tips.json', FOOD_TIPS);
console.log(`${TACO_FOODS.length} alimentos, ${FOOD_TIPS.length} dicas, ${EXERCISES.length} exercícios, ${PROGRAMS.length} programas, ${SUPPLEMENT_PRESETS.length} suplementos`);
