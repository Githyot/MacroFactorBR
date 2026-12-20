import Ionicons from '@expo/vector-icons/Ionicons';
import { useMemo, useState } from 'react';
import { Alert, Platform, Pressable, ScrollView, Text, TextInput, View } from 'react-native';

import { ListCard, ListRow, Section, Segmented } from '../components/diet';
import { Button, Card, Chips, colors, Field, Muted, parseInput, styles, Title, useTheme } from '../components/ui';
import { todayIso } from '../domain/foods';
import {
  formatAmount,
  formatBrl,
  groupedItems,
  listTotal,
  priceChange,
  priceHistory,
  regenerateList,
  SHOPPING_CATEGORIES,
  SHOPPING_UNITS,
  ShoppingCategory,
  shoppingCategory,
  shoppingKey,
  ShoppingListItem,
  ShoppingUnit,
  unitPrice,
} from '../domain/shopping';
import { newId, useAllFoods, useAppStore } from '../store/useAppStore';

type Tab = 'list' | 'plan' | 'prices';

const brDate = (iso: string) => iso.split('-').reverse().slice(0, 2).join('/');

function confirm(title: string, message: string, onOk: () => void) {
  if (Platform.OS === 'web') {
    if (globalThis.confirm?.(`${title}\n\n${message}`) ?? true) onOk();
    return;
  }
  Alert.alert(title, message, [
    { text: 'Cancelar', style: 'cancel' },
    { text: 'Confirmar', onPress: onOk },
  ]);
}

export default function ShoppingScreen() {
  useTheme();
  const foods = useAllFoods();
  const savedMeals = useAppStore((s) => s.savedMeals);
  const list = useAppStore((s) => s.shoppingList);
  const history = useAppStore((s) => s.shoppingHistory);
  const setShoppingList = useAppStore((s) => s.setShoppingList);
  const updateItem = useAppStore((s) => s.updateShoppingItem);
  const removeItem = useAppStore((s) => s.removeShoppingItem);
  const closeShoppingWeek = useAppStore((s) => s.closeShoppingWeek);
  const deleteWeek = useAppStore((s) => s.deleteShoppingWeek);

  const hasItems = Object.keys(list?.items ?? {}).length > 0;
  const [tab, setTab] = useState<Tab>(hasItems ? 'list' : 'plan');
  const [times, setTimes] = useState<Record<string, number>>(() => Object.fromEntries((list?.plan ?? []).map((p) => [p.mealId, p.times])));
  const [editing, setEditing] = useState<string | null>(null);
  const [adding, setAdding] = useState(false);

  const groups = useMemo(() => groupedItems(list), [list]);
  const items = Object.values(list?.items ?? {});
  const done = items.filter((i) => i.checked).length;
  const total = listTotal(items);

  const generate = () => {
    const plan = savedMeals.map((m) => ({ mealId: m.id, times: times[m.id] ?? 0 })).filter((p) => p.times > 0);
    setShoppingList(regenerateList(list, plan, savedMeals, foods, todayIso()));
    setTab('list');
  };

  const finish = () =>
    confirm(
      'Concluir a compra?',
      'A semana vai para o histórico com os preços que você anotou, e a lista fica vazia para a próxima (o plano de pratos continua).',
      () => closeShoppingWeek(),
    );

  return (
    <ScrollView style={styles.screen} contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
      <Segmented
        options={[
          { value: 'list', label: 'Lista' },
          { value: 'plan', label: 'Pratos da semana' },
          { value: 'prices', label: 'Preços' },
        ]}
        value={tab}
        onChange={setTab}
      />

      {tab === 'plan' ? (
        <>
          <Muted>
            Escolha quantas vezes vai comer cada prato nesta semana. A lista soma tudo em peso cru, que é como você compra (arroz cozido vira arroz cru, frango
            grelhado vira frango cru…).
          </Muted>
          {savedMeals.length === 0 ? (
            <Card>
              <Muted>Você ainda não tem pratos salvos. Monte uma refeição no diário e salve como prato para usar aqui.</Muted>
            </Card>
          ) : (
            <ListCard>
              {savedMeals.map((m, i) => {
                const n = times[m.id] ?? 0;
                const set = (v: number) => setTimes({ ...times, [m.id]: Math.max(0, Math.min(21, v)) });
                return (
                  <ListRow
                    key={m.id}
                    first={i === 0}
                    title={m.name}
                    subtitle={m.items.map((it) => foods[it.foodId]?.name.split(',')[0]).filter(Boolean).join(', ')}
                    right={
                      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
                        <Pressable accessibilityLabel={`Menos ${m.name}`} onPress={() => set(n - 1)} hitSlop={8}>
                          <Ionicons name="remove-circle-outline" size={26} color={n > 0 ? colors.primary : colors.muted} />
                        </Pressable>
                        <Text style={{ color: colors.text, fontWeight: '700', minWidth: 28, textAlign: 'center', fontVariant: ['tabular-nums'] }}>{n}×</Text>
                        <Pressable accessibilityLabel={`Mais ${m.name}`} onPress={() => set(n + 1)} hitSlop={8}>
                          <Ionicons name="add-circle" size={26} color={colors.primary} />
                        </Pressable>
                      </View>
                    }
                  />
                );
              })}
            </ListCard>
          )}
          <Button title={hasItems ? 'Atualizar a lista' : 'Gerar lista de compras'} onPress={generate} disabled={!Object.values(times).some((v) => v > 0)} />
          {hasItems ? <Muted>Atualizar mantém o que você já marcou, os preços e os itens que adicionou à mão.</Muted> : null}
        </>
      ) : null}

      {tab === 'list' ? (
        <>
          {hasItems ? (
            <Card>
              <View style={styles.rowBetween}>
                <Title>Semana de {brDate(list!.startDate)}</Title>
                <Text style={styles.macroValue}>
                  {done} de {items.length}
                </Text>
              </View>
              <Muted>{total > 0 ? `Gasto anotado: ${formatBrl(total)}` : 'Toque num item para anotar o preço pago.'}</Muted>
            </Card>
          ) : (
            <Card>
              <Title>Lista vazia</Title>
              <Muted style={{ marginBottom: 12 }}>Escolha os pratos da semana para gerar a lista, ou adicione itens à mão.</Muted>
              <Button title="Escolher os pratos" onPress={() => setTab('plan')} />
            </Card>
          )}

          {groups.map((g) => (
            <View key={g.category.key} style={{ gap: 8 }}>
              <Section title={`${g.category.emoji} ${g.category.label}`} />
              <ListCard>
                {g.items.map((it, i) => (
                  <ItemRow
                    key={it.id}
                    item={it}
                    first={i === 0}
                    open={editing === it.id}
                    change={priceChange(history, it)}
                    onToggle={() => updateItem({ ...it, checked: !it.checked })}
                    onOpen={() => setEditing(editing === it.id ? null : it.id)}
                    onSave={(next) => {
                      updateItem(next);
                      setEditing(null);
                    }}
                    onRemove={() => {
                      removeItem(it.id);
                      setEditing(null);
                    }}
                  />
                ))}
              </ListCard>
            </View>
          ))}

          {adding ? (
            <AddItem
              onCancel={() => setAdding(false)}
              onAdd={(it) => {
                const base = list ?? { startDate: todayIso(), plan: [], items: {} };
                setShoppingList({ ...base, items: { ...base.items, [it.id]: it } });
                setAdding(false);
              }}
            />
          ) : (
            <Button title="Adicionar item" variant="secondary" onPress={() => setAdding(true)} />
          )}
          {hasItems ? (
            <>
              <Button title="Concluir compra da semana" onPress={finish} />
              {done > 0 ? (
                <Button
                  title="Desmarcar tudo"
                  variant="secondary"
                  onPress={() => setShoppingList({ ...list!, items: Object.fromEntries(items.map((i) => [i.id, { ...i, checked: false }])) })}
                />
              ) : null}
            </>
          ) : null}
        </>
      ) : null}

      {tab === 'prices' ? <Prices history={history} onDelete={(id) => confirm('Apagar esta semana?', 'Os preços dela saem do histórico.', () => deleteWeek(id))} /> : null}
    </ScrollView>
  );
}

function ItemRow({
  item,
  first,
  open,
  change,
  onToggle,
  onOpen,
  onSave,
  onRemove,
}: {
  item: ShoppingListItem;
  first: boolean;
  open: boolean;
  change: ReturnType<typeof priceChange>;
  onToggle: () => void;
  onOpen: () => void;
  onSave: (i: ShoppingListItem) => void;
  onRemove: () => void;
}) {
  const [amount, setAmount] = useState(String(item.amount).replace('.', ','));
  const [unit, setUnit] = useState<ShoppingUnit>(item.unit);
  const [price, setPrice] = useState(item.priceBrl !== undefined ? String(item.priceBrl).replace('.', ',') : '');
  const up = unitPrice(item);
  const sub = [
    formatAmount(item.amount, item.unit),
    item.cookedGrams ? `pronto: ${item.cookedGrams} g` : undefined,
    up ? `${formatBrl(up.value)}/${up.per}` : undefined,
  ]
    .filter(Boolean)
    .join(' · ');
  return (
    <View style={{ borderTopWidth: first ? 0 : 1, borderTopColor: colors.border }}>
      <Pressable onPress={onOpen} style={({ pressed }) => ({ flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 12, paddingHorizontal: 16, opacity: pressed ? 0.6 : 1 })}>
        <Pressable accessibilityRole="checkbox" accessibilityState={{ checked: item.checked }} accessibilityLabel={item.name} onPress={onToggle} hitSlop={10}>
          <Ionicons name={item.checked ? 'checkmark-circle' : 'ellipse-outline'} size={26} color={item.checked ? colors.primary : colors.muted} />
        </Pressable>
        <View style={{ flex: 1 }}>
          <Text style={{ color: item.checked ? colors.muted : colors.text, fontSize: 15, fontWeight: '600', textDecorationLine: item.checked ? 'line-through' : 'none' }}>{item.name}</Text>
          <Text style={[styles.muted, { fontSize: 13, marginTop: 1 }]}>{sub}</Text>
        </View>
        <View style={{ alignItems: 'flex-end' }}>
          <Text style={{ color: item.priceBrl ? colors.text : colors.muted, fontVariant: ['tabular-nums'] }}>{item.priceBrl ? formatBrl(item.priceBrl) : 'R$ —'}</Text>
          {change ? (
            <Text style={{ fontSize: 12, color: change.changePct > 0 ? colors.danger : change.changePct < 0 ? colors.carbs : colors.muted }}>
              {change.changePct > 0 ? '▲' : change.changePct < 0 ? '▼' : '='} {Math.abs(change.changePct).toString().replace('.', ',')}%
            </Text>
          ) : null}
        </View>
      </Pressable>
      {open ? (
        <View style={{ paddingHorizontal: 16, paddingBottom: 14, gap: 8 }}>
          <Field label="Preço pago (total)" suffix="R$" keyboardType="decimal-pad" value={price} onChangeText={setPrice} placeholder="0,00" />
          <Field label="Quantidade" keyboardType="decimal-pad" value={amount} onChangeText={setAmount} />
          <Chips options={SHOPPING_UNITS.map((u) => ({ value: u, label: u }))} value={unit} onChange={setUnit} />
          <View style={{ flexDirection: 'row', gap: 8 }}>
            <View style={{ flex: 1 }}>
              <Button
                title="Salvar"
                onPress={() => {
                  const p = parseInput(price);
                  const a = parseInput(amount);
                  const { priceBrl: _old, ...rest } = item;
                  onSave({ ...rest, amount: a && a > 0 ? a : item.amount, unit, ...(p && p > 0 ? { priceBrl: Math.round(p * 100) / 100 } : {}) });
                }}
              />
            </View>
            <View style={{ flex: 1 }}>
              <Button title="Tirar da lista" variant="danger" onPress={onRemove} />
            </View>
          </View>
        </View>
      ) : null}
    </View>
  );
}

function AddItem({ onAdd, onCancel }: { onAdd: (i: ShoppingListItem) => void; onCancel: () => void }) {
  const [name, setName] = useState('');
  const [amount, setAmount] = useState('1');
  const [unit, setUnit] = useState<ShoppingUnit>('un');
  const [category, setCategory] = useState<ShoppingCategory>('other');
  const [touched, setTouched] = useState(false);
  return (
    <Card>
      <Title>Novo item</Title>
      <View style={styles.field}>
        <Text style={styles.fieldLabel}>Nome</Text>
        <TextInput
          placeholderTextColor={colors.muted}
          style={styles.input}
          value={name}
          placeholder="Ex.: sal, papel-toalha, creatina"
          onChangeText={(t) => {
            setName(t);
            if (!touched) setCategory(guessCategory(t));
          }}
        />
      </View>
      <Field label="Quantidade" keyboardType="decimal-pad" value={amount} onChangeText={setAmount} />
      <Chips options={SHOPPING_UNITS.map((u) => ({ value: u, label: u }))} value={unit} onChange={setUnit} />
      <Text style={styles.fieldLabel}>Seção</Text>
      <Chips
        options={SHOPPING_CATEGORIES.map((c) => ({ value: c.key, label: `${c.emoji} ${c.label}` }))}
        value={category}
        onChange={(c) => {
          setTouched(true);
          setCategory(c);
        }}
      />
      <View style={{ flexDirection: 'row', gap: 8, marginTop: 8 }}>
        <View style={{ flex: 1 }}>
          <Button title="Cancelar" variant="secondary" onPress={onCancel} />
        </View>
        <View style={{ flex: 1 }}>
          <Button
            title="Adicionar"
            disabled={!name.trim()}
            onPress={() => onAdd({ id: newId(), name: name.trim(), amount: parseInput(amount) || 1, unit, category, checked: false, manual: true })}
          />
        </View>
      </View>
    </Card>
  );
}

function guessCategory(name: string): ShoppingCategory {
  // Mesma regra da lista gerada.
  return name.trim() ? shoppingCategory(name) : 'other';
}

function Prices({ history, onDelete }: { history: ReturnType<typeof useAppStore.getState>['shoppingHistory']; onDelete: (id: string) => void }) {
  const weeks = [...history].sort((a, b) => b.startDate.localeCompare(a.startDate));
  const items = useMemo(() => {
    const names = new Map<string, string>();
    for (const w of history) for (const i of w.items) if (i.priceBrl) names.set(shoppingKey(i.name), i.name);
    return [...names.values()]
      .map((name) => ({ name, points: priceHistory(history, name) }))
      .filter((x) => x.points.length > 0)
      .sort((a, b) => a.name.localeCompare(b.name, 'pt-BR'));
  }, [history]);

  if (weeks.length === 0) {
    return (
      <Card>
        <Title>Sem histórico ainda</Title>
        <Muted>Anote o preço de cada item na lista e toque em “Concluir compra da semana”. As semanas ficam guardadas aqui para comparar.</Muted>
      </Card>
    );
  }
  const totals = weeks.filter((w) => w.totalBrl > 0);
  const avg = totals.length ? totals.reduce((s, w) => s + w.totalBrl, 0) / totals.length : 0;
  return (
    <>
      <Card>
        <Title>Gasto por semana</Title>
        <Muted>{totals.length ? `Média: ${formatBrl(avg)} por semana (${totals.length} ${totals.length === 1 ? 'semana' : 'semanas'})` : 'Nenhum preço anotado ainda.'}</Muted>
      </Card>
      <ListCard>
        {weeks.map((w, i) => {
          const prev = weeks[i + 1];
          const diff = prev && prev.totalBrl > 0 && w.totalBrl > 0 ? Math.round(((w.totalBrl - prev.totalBrl) / prev.totalBrl) * 1000) / 10 : undefined;
          return (
            <ListRow
              key={w.id}
              first={i === 0}
              icon="cart-outline"
              title={`Semana de ${brDate(w.startDate)}`}
              subtitle={`${w.items.length} itens${diff !== undefined ? ` · ${diff > 0 ? '+' : ''}${String(diff).replace('.', ',')}% vs. anterior` : ''}`}
              right={
                <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
                  <Text style={{ color: colors.text, fontWeight: '600', fontVariant: ['tabular-nums'] }}>{w.totalBrl > 0 ? formatBrl(w.totalBrl) : '—'}</Text>
                  <Pressable onPress={() => onDelete(w.id)} accessibilityLabel="Apagar semana" hitSlop={8}>
                    <Ionicons name="trash-outline" size={18} color={colors.muted} />
                  </Pressable>
                </View>
              }
            />
          );
        })}
      </ListCard>
      {items.length ? (
        <>
          <Section title="Preço por item" />
          <ListCard>
            {items.map((x, i) => {
              const last = x.points[x.points.length - 1];
              const prev = x.points.length > 1 ? x.points[x.points.length - 2] : undefined;
              const pct = prev && prev.unitPrice.per === last.unitPrice.per ? Math.round(((last.unitPrice.value - prev.unitPrice.value) / prev.unitPrice.value) * 1000) / 10 : undefined;
              return (
                <ListRow
                  key={x.name}
                  first={i === 0}
                  title={x.name}
                  subtitle={x.points
                    .slice(-4)
                    .map((p) => `${brDate(p.date)} ${formatBrl(p.unitPrice.value)}`)
                    .join(' · ')}
                  right={
                    <View style={{ alignItems: 'flex-end' }}>
                      <Text style={{ color: colors.text, fontVariant: ['tabular-nums'] }}>
                        {formatBrl(last.unitPrice.value)}/{last.unitPrice.per}
                      </Text>
                      {pct !== undefined ? (
                        <Text style={{ fontSize: 12, color: pct > 0 ? colors.danger : pct < 0 ? colors.carbs : colors.muted }}>
                          {pct > 0 ? '▲' : pct < 0 ? '▼' : '='} {String(Math.abs(pct)).replace('.', ',')}%
                        </Text>
                      ) : null}
                    </View>
                  }
                />
              );
            })}
          </ListCard>
        </>
      ) : null}
    </>
  );
}
