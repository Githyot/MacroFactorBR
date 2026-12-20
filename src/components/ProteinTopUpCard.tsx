// Aviso do fim do dia: a comida não bateu a meta de proteína → dose de whey sugerida, registrada em um toque.

import { useEffect, useState } from 'react';
import { Text, View } from 'react-native';

import { DiaryEntry, Food, todayIso } from '../domain/foods';
import { hasDose, pickWhey, proteinTopUp, TOP_UP_MEAL, topUpDue, topUpSettings } from '../domain/proteinTopUp';
import { Nutrients } from '../domain/nutrients';
import { useAppStore } from '../store/useAppStore';
import { Button, Card, colors, Muted, styles, Title } from './ui';

const fmt = (n: number) => (Math.round(n * 10) / 10).toLocaleString('pt-BR');

function useNowMinutes(): number {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const t = setInterval(() => setNow(new Date()), 60_000);
    return () => clearInterval(t);
  }, []);
  return now.getHours() * 60 + now.getMinutes();
}

export function ProteinTopUpCard({
  date,
  totals,
  targetProtein,
  targetKcal,
  entries,
  foods,
}: {
  date: string;
  totals: Nutrients;
  targetProtein: number;
  targetKcal: number;
  entries: DiaryEntry[];
  foods: Record<string, Food>;
}) {
  const settings = useAppStore((s) => s.proteinTopUp);
  const customFoods = useAppStore((s) => s.customFoods);
  const addEntry = useAppStore((s) => s.addEntry);
  const dismiss = useAppStore((s) => s.dismissProteinTopUp);
  const now = useNowMinutes();

  if (!topUpDue(settings, date, todayIso(), now, entries)) return null;
  const cfg = topUpSettings(settings);
  const whey = pickWhey(settings, foods, new Set(Object.keys(customFoods)));
  const r = proteinTopUp({ eatenProtein: totals.protein ?? 0, eatenKcal: totals.kcal ?? 0, targetProtein, targetKcal, whey, minGapG: cfg.minGapG });
  if (r.status === 'met' || r.status === 'small') return null;

  if (!hasDose(r) || !whey) {
    return (
      <Card>
        <Title>Faltam {fmt(r.gap)} g de proteína</Title>
        <Muted>Cadastre o seu whey (pelo rótulo ou código de barras) para o app sugerir a dose que fecha o dia.</Muted>
        <View style={{ marginTop: 10 }}>
          <Button title="Hoje não" variant="secondary" onPress={() => dismiss(date)} />
        </View>
      </Card>
    );
  }

  return (
    <Card>
      <Title>Faltam {fmt(r.gap)} g de proteína</Title>
      {r.status === 'far_below' ? (
        <View style={[styles.warning, { marginBottom: 10 }]}>
          <Text style={styles.warningText}>
            O dia ficou muito abaixo da meta. O whey cobre no máximo {fmt(r.protein)} g; ainda faltariam {fmt(r.remainingGap)} g. Vale uma refeição com
            comida de verdade.
          </Text>
        </View>
      ) : null}
      <Text style={[styles.text, { fontSize: 15 }]}>
        {r.status === 'far_below' ? 'Dose máxima' : 'Sugestão'}: <Text style={{ fontWeight: '700' }}>{r.label}</Text> de {whey.name}
        {whey.brand ? ` (${whey.brand})` : ''}
      </Text>
      <Text style={[styles.muted, { marginTop: 4 }]}>
        <Text style={{ color: colors.protein }}>+{fmt(r.protein)} g de proteína</Text>, +{r.kcal} kcal · calorias do dia ficam em {r.kcalAfter} de {targetKcal}
      </Text>
      {r.overKcal ? (
        <View style={[styles.warning, { marginTop: 8 }]}>
          <Text style={styles.warningText}>Com a dose você passa {r.kcalAfter - targetKcal} kcal da meta. A decisão é sua.</Text>
        </View>
      ) : null}
      <View style={{ flexDirection: 'row', gap: 8, marginTop: 12 }}>
        <View style={{ flex: 1 }}>
          <Button title="Registrar dose" onPress={() => addEntry({ date, meal: TOP_UP_MEAL, foodId: whey.id, grams: r.grams, note: r.label })} />
        </View>
        <View style={{ flex: 1 }}>
          <Button title="Hoje não" variant="secondary" onPress={() => dismiss(date)} />
        </View>
      </View>
    </Card>
  );
}
