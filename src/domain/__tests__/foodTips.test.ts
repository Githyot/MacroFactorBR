import { describe, expect, it } from '@jest/globals';

import { FOOD_TIPS } from '../../data/foodTips';
import { tipsFor } from '../foodTips';

const ids = (name: string, category?: string) => tipsFor({ name, category }).map((t) => t.id);

describe('dicas dos alimentos', () => {
  it('frutas e verduras frescas ganham limpeza e armazenamento', () => {
    expect(ids('Alface, crespa, crua', 'Verduras, hortaliças e derivados')).toEqual(['hortifruti-limpeza', 'hortifruti-armazenamento']);
    expect(ids('Banana prata')).toEqual(['hortifruti-limpeza', 'hortifruti-armazenamento']);
    expect(ids('Batata, doce, crua', 'Verduras, hortaliças e derivados')).toEqual(['hortifruti-limpeza', 'hortifruti-armazenamento']);
  });

  it('processados e pratos prontos não', () => {
    expect(ids('Laranja, pêra, suco', 'Frutas e derivados')).toEqual([]);
    expect(ids('Goiaba, doce em pasta', 'Frutas e derivados')).toEqual([]);
    expect(ids('Pão, de queijo, assado', 'Verduras, hortaliças e derivados')).toEqual([]);
  });

  it('dicas específicas', () => {
    expect(ids('Arroz, integral, cozido', 'Cereais e derivados')).toEqual(['arroz-arsenio']);
    expect(ids('Arroz carreteiro')).toEqual([]);
    expect(ids('Maçã, Fuji, com casca, crua', 'Frutas e derivados')).toContain('maca-casca');
    expect(ids('Feijão, carioca, cru', 'Leguminosas e derivados')).toEqual(['feijao-gases', 'feijao-cozimento']);
    expect(ids('Feijão, broto, cru', 'Verduras, hortaliças e derivados')).not.toContain('feijao-gases');
    expect(ids('Batata, inglesa, crua', 'Verduras, hortaliças e derivados')).toContain('batata-verde');
    expect(ids('Batata, doce, crua', 'Verduras, hortaliças e derivados')).not.toContain('batata-verde');
    expect(ids('Mandioca, cozida', 'Verduras, hortaliças e derivados')).toEqual(['mandioca-cozida']);
    expect(ids('Farinha, de mandioca, torrada', 'Verduras, hortaliças e derivados')).toEqual([]);
  });

  it('toda dica tem fonte com endereço', () => {
    for (const t of FOOD_TIPS) {
      expect(t.sources.length).toBeGreaterThan(0);
      for (const s of t.sources) expect(s.url).toMatch(/^https:\/\//);
    }
  });
});
