import { describe, expect, it } from '@jest/globals';

import { Food } from '../foods';
import {
  dismissTopUp,
  doseLabel,
  maxDoseGrams,
  pickWhey,
  proteinTopUp,
  topUpDue,
  topUpSettings,
  wheyOptions,
} from '../proteinTopUp';

const food = (id: string, name: string, protein: number, kcal: number, extra: Partial<Food> = {}): Food => ({ id, name, source: 'manual', per100g: { protein, kcal }, createdAt: '', ...extra });
const ISOLADO = food('iso', 'Whey Protein Isolado Sabor Natural', 90, 390, { brand: 'Growth Supplements' });
const SWIFT = food('swift', 'Whey Protein Concentrado', 70, 370, { brand: 'Swift' });
const BEBIDA = food('bebida', 'Whey Fit Sabor Cappuccino', 6, 54, { liquid: true });
const FRANGO = food('frango', 'Frango grelhado', 32, 159);
const FOODS: Record<string, Food> = { iso: ISOLADO, swift: SWIFT, bebida: BEBIDA, frango: FRANGO };

describe('dose de whey para fechar a proteína', () => {
  it('não sugere quando bateu a meta ou falta até o limite', () => {
    expect(proteinTopUp({ eatenProtein: 160, eatenKcal: 1700, targetProtein: 157, targetKcal: 1710, whey: ISOLADO }).status).toBe('met');
    const small = proteinTopUp({ eatenProtein: 148, eatenKcal: 1600, targetProtein: 157, targetKcal: 1710, whey: ISOLADO });
    expect(small).toEqual({ status: 'small', gap: 9 });
  });

  it('arredonda para meia dose e mostra o impacto nas calorias', () => {
    // Faltam 25 g: 27,8 g de isolado → 30 g (1 dose) = 27 g de proteína, 117 kcal.
    const r = proteinTopUp({ eatenProtein: 132, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: ISOLADO });
    expect(r).toMatchObject({ status: 'suggest', gap: 25, grams: 30, label: '1 dose (30 g)', protein: 27, kcal: 117, kcalAfter: 1617, overKcal: false, remainingGap: 0 });
  });

  it('meia dose para pouca falta', () => {
    const r = proteinTopUp({ eatenProtein: 145, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: ISOLADO });
    expect(r).toMatchObject({ status: 'suggest', grams: 15, label: 'meia dose (15 g)' });
  });

  it('avisa quando a dose passa da meta de calorias', () => {
    const r = proteinTopUp({ eatenProtein: 130, eatenKcal: 1650, targetProtein: 157, targetKcal: 1710, whey: ISOLADO });
    expect(r).toMatchObject({ status: 'suggest', overKcal: true });
  });

  it('teto de ~40 g de proteína: acima disso avisa que o dia ficou muito abaixo', () => {
    expect(maxDoseGrams(90)).toBe(45);
    expect(maxDoseGrams(70)).toBe(60);
    const r = proteinTopUp({ eatenProtein: 90, eatenKcal: 1200, targetProtein: 157, targetKcal: 1710, whey: ISOLADO });
    expect(r).toMatchObject({ status: 'far_below', gap: 67, grams: 45, protein: 40.5, remainingGap: 26.5 });
  });

  it('com o concentrado da Swift a dose é maior', () => {
    const r = proteinTopUp({ eatenProtein: 132, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710, whey: SWIFT });
    // 25 / 0,7 = 35,7 g → 30 g (21 g de proteína); faltam 4 g, abaixo do limite.
    expect(r).toMatchObject({ status: 'suggest', grams: 30, protein: 21, remainingGap: 4 });
  });

  it('sem whey cadastrado não sugere dose', () => {
    expect(proteinTopUp({ eatenProtein: 100, eatenKcal: 1500, targetProtein: 157, targetKcal: 1710 }).status).toBe('no_whey');
  });

  it('nomes das medidas', () => {
    expect(doseLabel(45)).toBe('1 dose e meia (45 g)');
    expect(doseLabel(60)).toBe('2 doses (60 g)');
  });
});

describe('escolha do whey e horário', () => {
  it('lista só pó de whey, os da conta primeiro e com mais proteína', () => {
    expect(wheyOptions(FOODS, new Set(['swift'])).map((f) => f.id)).toEqual(['swift', 'iso']);
    expect(wheyOptions(FOODS).map((f) => f.id)).toEqual(['iso', 'swift']);
  });

  it('usa o whey escolhido; sem escolha, o melhor', () => {
    expect(pickWhey({ foodId: 'swift' }, FOODS)?.id).toBe('swift');
    expect(pickWhey({ foodId: 'apagado' }, FOODS)?.id).toBe('iso');
    expect(pickWhey(undefined, FOODS)?.id).toBe('iso');
  });

  it('padrões: ligado, 20h, 10 g', () => {
    expect(topUpSettings(undefined)).toEqual({ enabled: true, checkTime: '20:00', foodId: undefined, minGapG: 10, dismissed: [] });
    expect(topUpSettings({ checkTime: '25:00', minGapG: -1 }).checkTime).toBe('20:00');
  });

  it('checa depois do horário ou com o jantar registrado, só hoje e sem "Hoje não"', () => {
    const today = '2026-12-20';
    expect(topUpDue(undefined, today, today, 19 * 60, [])).toBe(false);
    expect(topUpDue(undefined, today, today, 20 * 60, [])).toBe(true);
    expect(topUpDue(undefined, today, today, 13 * 60, [{ meal: 'dinner' }])).toBe(true);
    expect(topUpDue(undefined, '2026-12-19', today, 21 * 60, [])).toBe(false);
    expect(topUpDue({ enabled: false }, today, today, 21 * 60, [])).toBe(false);
    expect(topUpDue(dismissTopUp(undefined, today), today, today, 21 * 60, [])).toBe(false);
  });

  it('"Hoje não" guarda só os dias recentes', () => {
    let s = {};
    for (let d = 1; d <= 20; d++) s = dismissTopUp(s, `2026-12-${String(d).padStart(2, '0')}`);
    expect(topUpSettings(s).dismissed).toHaveLength(14);
    expect(topUpSettings(s).dismissed[0]).toBe('2026-12-07');
  });
});
