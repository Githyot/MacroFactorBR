import { router, Stack, useLocalSearchParams } from 'expo-router';
import { useMemo, useState } from 'react';
import { ScrollView, Text, View } from 'react-native';

import { Button, Card, Chips, colors, Muted, ProgressBar, styles, useTheme } from '../components/ui';
import { addDays, dayTotals, todayIso } from '../domain/foods';
import { microCoverage, microStatus, microTargets, suggestFoodsFor } from '../domain/micros';
import { formatAmount, NUTRIENT_BY_KEY, Nutrients, scaleNutrients, sumNutrients } from '../domain/nutrients';
import { hasFeature } from '../domain/pro';
import { sodiumLimit } from '../domain/sodium';
import { supplementNutrients } from '../domain/supplements';
import { ageFromBirthDate } from '../domain/targets';

/** Nutrientes que a TACO não informa: só rótulos e Open Food Facts trazem. */
const NOT_IN_TACO = new Set(['vitaminD', 'vitaminB12', 'selenium', 'iodine', 'vitaminE', 'vitaminK', 'folate', 'biotin', 'pantothenicAcid', 'choline']);
import { usePro } from '../hooks/usePro';
import { useAllFoods, useAppStore } from '../store/useAppStore';

export default function MicrosScreen() {
  useTheme();
  const params = useLocalSearchParams<{ date?: string }>();
  const date = params.date ?? todayIso();
  const profile = useAppStore((s) => s.profile);
  const entries = useAppStore((s) => s.entries);
  const foods = useAllFoods();
  const supplements = useAppStore((s) => s.supplements);
  const supplementLog = useAppStore((s) => s.supplementLog);
  const sodiumLimitMg = useAppStore((s) => s.sodiumLimitMg);
  const isPro = usePro();
  const [range, setRange] = useState<'day' | 'week'>('day');

  const status = useMemo(() => {
    if (!profile) return [];
    let totals: Nutrients;
    let supp: Nutrients;
    let used = entries.filter((e) => e.date === date);
    if (range === 'day') {
      totals = dayTotals(used, foods);
      supp = supplementNutrients(supplements, supplementLog[date]);
    } else {
      // Média dos dias com registro nos últimos 7 dias.
      const from = addDays(date, -6);
      const week = entries.filter((e) => e.date >= from && e.date <= date);
      used = week;
      const days = new Set(week.map((e) => e.date)).size || 1;
      totals = scaleNutrients(dayTotals(week, foods), 100 / days);
      const dates = Array.from({ length: 7 }, (_, i) => addDays(date, -i));
      const loggedDays = dates.filter((d) => Object.keys(supplementLog[d] ?? {}).length > 0).length || 1;
      const weekSupp = dates.map((d) => supplementNutrients(supplements, supplementLog[d]));
      supp = scaleNutrients(sumNutrients(weekSupp), 100 / loggedDays);
    }
    return microStatus(totals, microTargets(profile.sex, ageFromBirthDate(profile.birthDate), sodiumLimit(sodiumLimitMg)), microCoverage(used, foods), supp);
  }, [profile, entries, foods, date, range, supplements, supplementLog, sodiumLimitMg]);

  const foodList = useMemo(() => Object.values(foods).filter((f) => !f.archived), [foods]);
  const showSuggestions = hasFeature(isPro, 'microsFull');

  if (!profile) {
    return (
      <View style={styles.content}>
        <Muted>Configure seu perfil primeiro.</Muted>
      </View>
    );
  }

  return (
    <ScrollView style={styles.screen} contentContainerStyle={styles.content}>
      <Stack.Screen options={{ title: 'Micronutrientes' }} />
      <Chips
        options={[
          { value: 'day', label: 'Dia' },
          { value: 'week', label: 'Média de 7 dias' },
        ]}
        value={range}
        onChange={setRange}
      />
      <Muted>
        Alvos para {profile.sex === 'male' ? 'homens' : 'mulheres'} de {ageFromBirthDate(profile.birthDate)} anos (DRIs). Valores da TACO e dos
        rótulos; alimentos sem dado do micronutriente contam como zero.
      </Muted>
      {status.map((m) => {
        const info = NUTRIENT_BY_KEY[m.key];
        const lacking = m.known && m.kind === 'min' && !m.ok;
        const suggestions = lacking && showSuggestions ? suggestFoodsFor(m.key, foodList, 3) : [];
        return (
          <Card key={m.key}>
            <View style={styles.rowBetween}>
              <Text style={styles.macroLabel}>{info.label}</Text>
              <Text style={[styles.macroValue, !m.ok && { color: m.kind === 'max' ? colors.danger : colors.warn }]}>
                {formatAmount(m.value, info.unit)} / {m.kind === 'max' ? 'máx. ' : ''}
                {formatAmount(m.target, info.unit)}
              </Text>
            </View>
            {!m.known ? (
              <Muted style={{ marginBottom: 4 }}>
                Sem dados suficientes: a maior parte do que você registrou não informa {info.label.toLowerCase()}
                {NOT_IN_TACO.has(m.key) ? ' (a TACO não traz esse nutriente; rótulos escaneados trazem)' : ''}.
              </Muted>
            ) : null}
            {m.fromSupplements > 0 ? <Muted style={{ marginBottom: 4 }}>Inclui {formatAmount(m.fromSupplements, info.unit)} de suplementos.</Muted> : null}
            <ProgressBar value={m.value} target={m.target} color={m.kind === 'max' ? (m.ok ? colors.muted : colors.danger) : m.ok ? colors.primary : colors.carbs} />
            {suggestions.length > 0 ? (
              <View style={{ marginTop: 8 }}>
                <Muted>Boas fontes:</Muted>
                {suggestions.map((s) => (
                  <Text
                    key={s.food.id}
                    style={{ color: colors.primary, marginTop: 2 }}
                    onPress={() => router.push({ pathname: '/food/[id]', params: { id: s.food.id, date } })}
                  >
                    • {s.food.name}: {formatAmount(s.amount, info.unit)} em {s.portionLabel} ({Math.round(s.kcal)} kcal)
                  </Text>
                ))}
              </View>
            ) : null}
          </Card>
        );
      })}
      {!showSuggestions ? <Button title="Ver sugestões de alimentos (Pro)" variant="secondary" onPress={() => router.push('/pro')} /> : null}
    </ScrollView>
  );
}
