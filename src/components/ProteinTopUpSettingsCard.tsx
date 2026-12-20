// Configurações do whey de reserva: ligar/desligar, horário da checagem, qual whey e o limite mínimo.

import { useState } from 'react';
import { Pressable, Text, View } from 'react-native';

import { Food } from '../domain/foods';
import { pickWhey, topUpSettings, wheyOptions } from '../domain/proteinTopUp';
import { useAppStore } from '../store/useAppStore';
import { Card, Field, Muted, parseInput, styles, Title, ToggleRow } from './ui';

export function ProteinTopUpSettingsCard({ foods }: { foods: Record<string, Food> }) {
  const raw = useAppStore((s) => s.proteinTopUp);
  const customFoods = useAppStore((s) => s.customFoods);
  const update = useAppStore((s) => s.updateProteinTopUp);
  const cfg = topUpSettings(raw);
  const [time, setTime] = useState(cfg.checkTime);
  const [gap, setGap] = useState(String(cfg.minGapG));
  const options = wheyOptions(foods, new Set(Object.keys(customFoods))).slice(0, 8);
  const chosen = pickWhey(raw, foods, new Set(Object.keys(customFoods)));

  return (
    <Card>
      <Title>Whey de reserva</Title>
      <Muted style={{ marginBottom: 10 }}>
        O whey fica fora das refeições fixas. No fim do dia, se a comida não bateu a meta de proteína, o Diário sugere a dose que falta.
      </Muted>
      <ToggleRow label="Sugerir whey no fim do dia" value={cfg.enabled} onChange={(enabled) => update({ enabled })} />
      {cfg.enabled ? (
        <>
          <View style={styles.row}>
            <Field
              label="Horário da checagem"
              value={time}
              onChangeText={setTime}
              onEndEditing={() => {
                const t = time.trim().padStart(5, '0');
                if (/^([01]\d|2[0-3]):[0-5]\d$/.test(t)) update({ checkTime: t });
                else setTime(cfg.checkTime);
              }}
              placeholder="20:00"
            />
            <Field
              label="Sugerir se faltar mais de"
              suffix="g"
              value={gap}
              onChangeText={setGap}
              onEndEditing={() => {
                const n = parseInput(gap);
                if (n !== undefined && n >= 0 && n <= 100) update({ minGapG: n });
                else setGap(String(cfg.minGapG));
              }}
              keyboardType="decimal-pad"
            />
          </View>
          <Muted style={{ marginBottom: 8 }}>Também checa assim que você registra o jantar ou a ceia.</Muted>
          <Text style={styles.fieldLabel}>Qual whey usar</Text>
          {options.length === 0 ? <Muted>Cadastre o seu whey pelo rótulo ou código de barras para ele aparecer aqui.</Muted> : null}
          <View style={styles.chips}>
            {options.map((f) => {
              const on = chosen?.id === f.id;
              return (
                <Pressable key={f.id} onPress={() => update({ foodId: f.id })} style={[styles.chip, on && styles.chipActive]} accessibilityState={{ selected: on }}>
                  <Text style={[styles.chipText, on && styles.chipTextActive]}>
                    {f.name}
                    {f.brand ? ` (${f.brand})` : ''} · {Math.round(f.per100g.protein ?? 0)} g/100 g
                  </Text>
                </Pressable>
              );
            })}
          </View>
        </>
      ) : null}
    </Card>
  );
}
