// Ponto de entrada do pacote de lógica usado pelo conector do Claude (supabase/functions/mcp).
// A função do Supabase roda em Deno e não resolve os imports sem extensão do app, então este
// arquivo é empacotado com esbuild em supabase/functions/mcp/domain.generated.js:
//   npm run mcp:build
// Assim o conector calcula metas, totais e recordes exatamente como o app.

export { TACO_FOODS } from '../src/data/taco';
export { estimateAdaptiveTdee, trendWeights } from '../src/domain/adaptiveTdee';
export { dayTotals, searchFoods, MEALS } from '../src/domain/foods';
export { FOOD_TIP_KIND_LABEL, tipsFor } from '../src/domain/foodTips';
export { edibleFraction, WHOLE_FRUIT_LABEL } from '../src/domain/measures';
export { DAILY_REFERENCE, LEGACY_SWIFT_NUTRIENT_KEYS, NUTRIENTS, scaleNutrients, sumNutrients } from '../src/domain/nutrients';
export { basePreparation, gramsPerPreparedGram, measuredFactor, PREP_LABEL, PREPARATIONS, preparationsFor, prepMeasureLabel } from '../src/domain/preparation';
export { dismissTopUp, hasDose, pickWhey, proteinTopUp, TOP_UP_MEAL, topUpDue, topUpSettings, wheyOptions } from '../src/domain/proteinTopUp';
export { saltGrams, SODIUM_LIMIT_DEFAULT, SODIUM_LIMIT_MAX, SODIUM_LIMIT_MIN, sodiumDay, sodiumLimit } from '../src/domain/sodium';
export { recipeFinalWeight, recipeRawWeight, recipeToFood } from '../src/domain/recipes';
export {
  closeWeek,
  groupedItems,
  listTotal,
  priceChange,
  priceHistory,
  regenerateList,
  SHOPPING_CATEGORIES,
  SHOPPING_UNITS,
  shoppingCategory,
  shoppingKey,
  unitPrice,
} from '../src/domain/shopping';
export { ACTIVITY_FACTORS, computeTargets, dayTargets, explainTargets, GOALS, proteinPerMealRange, TRAINING_LEVELS } from '../src/domain/targets';
export { EQUIPMENT_LABEL, EXERCISES, MUSCLE_LABEL, searchExercises } from '../src/domain/workout/exercises';
export { completedSets, estimate1RM, isWorkingSet, personalRecords, setsPerMuscle, workoutDurationMin, workoutVolume, WEEKLY_SETS_RANGE } from '../src/domain/workout/training';
