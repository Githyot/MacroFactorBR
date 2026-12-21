import { router, useLocalSearchParams } from 'expo-router';
import { ScrollView, Text, View } from 'react-native';

import { ListCard, ListRow, Pill } from '../components/diet';
import { Card, Chips, colors, Muted, ProgressBar, styles, useTheme } from '../components/ui';
import { todayIso } from '../domain/foods';
import { SODIUM_LIMIT_OPTIONS, sodiumLimit } from '../domain/sodium';
import { useDay } from '../hooks/useDay';
import { useAppStore } from '../store/useAppStore';

const fmtInt = (n: number) => Math.round(n).toLocaleString('pt-BR');
const fmt1 = (n: number) => n.toFixed(1).replace('.', ',');

/** Sódio do dia: total, sal equivalente, limite escolhido, de onde veio e o que ficou sem dado. */
export default function SodiumScreen() {
  useTheme();
  const params = useLocalSearchParams<{ date?: string }>();
  const date = params.date ?? todayIso();
  const day = useDay(date);
  const limit = sodiumLimit(useAppStore((s) => s.sodiumLimitMg));
  const setSodiumLimit = useAppStore((s) => s.setSodiumLimit);
  const s = day.sodium;
  const color = s.status === 'over' ? colors.danger : s.status === 'near' ? colors.warn : colors.kcal;
  const options = SODIUM_LIMIT_OPTIONS.some((o) => o.mg === limit)
    ? SODIUM_LIMIT_OPTIONS
    : [...SODIUM_LIMIT_OPTIONS, { mg: limit, label: `${fmtInt(limit)} mg (personalizado)` }];

  return (
    <ScrollView style={styles.screen} contentContainerStyle={styles.content}>
      <Card>
        <View style={{ flexDirection: 'row', alignItems: 'baseline', gap: 6 }}>
          <Text style={{ fontSize: 30, fontWeight: '800', color: s.status === 'over' ? colors.danger : colors.text, fontVariant: ['tabular-nums'] }}>
            {fmtInt(s.mg)}
          </Text>
          <Text style={styles.muted}>de máx. {fmtInt(s.limitMg)} mg</Text>
        </View>
        <View style={{ marginVertical: 10 }}>
          <ProgressBar value={s.mg} target={s.limitMg} color={color} />
        </View>
        <Text style={{ color: colors.text, fontSize: 14 }}>
          {s.status === 'over' ? `Passou ${fmtInt(s.mg - s.limitMg)} mg do limite.` : `Cabem mais ${fmtInt(s.leftMg)} mg hoje.`} Equivale a {fmt1(s.saltG)} g de sal.
        </Text>
        <Muted style={{ marginTop: 6, fontSize: 12 }}>
          Sódio é teto, não meta. 1 g de sódio = 2,5 g de sal de cozinha (1 colher de chá de sal ≈ 5 g ≈ 2.000 mg de sódio).
        </Muted>
      </Card>

      {s.missing.length ? (
        <View style={styles.warning}>
          <Text style={styles.warningText}>
            {s.missing.length === 1 ? '1 alimento do dia não informa' : `${s.missing.length} alimentos do dia não informam`} sódio, então o total pode estar abaixo do real. Complete o
            rótulo deles para a conta fechar.
          </Text>
        </View>
      ) : null}

      {s.sources.length ? (
        <>
          <Text style={[styles.muted, { marginTop: 8, marginBottom: 6, fontWeight: '700' }]}>DE ONDE VEIO</Text>
          <ListCard>
            {s.sources.slice(0, 8).map((src, i) => (
              <ListRow
                key={src.foodId}
                first={i === 0}
                title={src.name}
                right={`${fmtInt(src.mg)} mg · ${Math.round(src.pct * 100)}%`}
                onPress={() => router.push({ pathname: '/food/[id]', params: { id: src.foodId } })}
              />
            ))}
          </ListCard>
        </>
      ) : (
        <Muted style={{ marginTop: 8 }}>Nenhum sódio registrado neste dia.</Muted>
      )}

      {s.missing.length ? (
        <>
          <Text style={[styles.muted, { marginTop: 14, marginBottom: 6, fontWeight: '700' }]}>SEM DADO DE SÓDIO</Text>
          <ListCard>
            {s.missing.map((m, i) => (
              <ListRow
                key={m.foodId}
                first={i === 0}
                title={m.name}
                subtitle={`${fmtInt(m.grams)} g no dia`}
                right={<Pill tone="warn" text="completar" />}
                onPress={() => router.push({ pathname: '/food/[id]', params: { id: m.foodId } })}
              />
            ))}
          </ListCard>
        </>
      ) : null}

      <Text style={[styles.muted, { marginTop: 14, marginBottom: 6, fontWeight: '700' }]}>LIMITE DIÁRIO</Text>
      <Card>
        <Chips options={options.map((o) => ({ value: String(o.mg), label: o.label }))} value={String(limit)} onChange={(v) => setSodiumLimit(Number(v))} />
        <Muted style={{ marginTop: 8, fontSize: 12 }}>
          OMS e ANVISA: até 2.000 mg por dia (5 g de sal). A American Heart Association considera 1.500 mg o ideal e as Academias de Ciências dos EUA
          usam 2.300 mg como teto. Quem treina pesado e sua muito perde sódio no suor; se o seu médico indicar outro valor, ele pode ser ajustado
          pelo Claude.
        </Muted>
      </Card>
    </ScrollView>
  );
}
