// Dicas de limpeza, armazenamento e preparo, mostradas na tela do alimento (Expo e iPhone) e pelo
// conector do Claude (get_food_tips). Cada dica cita a fonte; nada de "não coma" sem evidência.
// O iPhone lê a cópia em apple/HeavyFactorCore/.../Resources/food-tips.json:
// depois de mudar aqui, rode `npx tsx scripts/export-taco-swift.ts` e `npm run mcp:build`.

export type FoodTipKind = 'limpeza' | 'armazenamento' | 'preparo' | 'atencao';

export type FoodTip = {
  id: string;
  kind: FoodTipKind;
  title: string;
  text: string;
  sources: { name: string; url: string }[];
  /**
   * Quando a dica vale (nome sem acento e em minúsculas):
   * - first: a primeira palavra do nome é uma destas, ou categories: a categoria da TACO é uma destas
   *   (basta uma das duas);
   * - none: nenhum destes trechos aparece no nome (tira sucos, doces, farinhas, pratos prontos…).
   */
  match: { first?: string[]; categories?: string[]; none?: string[] };
};

const ANVISA_HIGIENE = {
  name: 'ANVISA: para desinfetar hortaliças, use água e produto próprio para alimentos',
  url: 'https://www.gov.br/anvisa/en/updates/to-disinfect-produce-use-water-and-a-proper-solution-specifically-designed-for-food',
};
const FDA_PRODUCE = { name: 'FDA: 7 dicas para limpar frutas e verduras', url: 'https://www.fda.gov/consumers/consumer-updates/7-tips-cleaning-fruits-vegetables' };
const UMN_PRODUCE = {
  name: 'University of Minnesota Extension: lavando frutas e verduras',
  url: 'https://extension.umn.edu/food-safety-basics/washing-fresh-fruits-and-vegetables',
};
const EMBRAPA_FEIJAO = {
  name: 'Embrapa Arroz e Feijão: Fundamentos para uma agricultura sustentável, cap. 22 (qualidade nutricional do feijão)',
  url: 'https://www.infoteca.cnptia.embrapa.br/infoteca/bitstream/doc/658152/1/cap22-2009-fundamentos.pdf',
};

/** Trechos de nome que indicam produto processado ou prato pronto (a dica de fruta/verdura fresca não vale). */
const PROCESSADOS = [
  'suco', 'polpa', 'doce em', 'cascao', 'calda', 'geleia', 'desidrat', 'passa', 'chips', 'nectar', 'refresco', 'enlatad', 'conserva',
  'extrato', 'molho', 'pure', 'farinha', 'fecula', 'polvilho', 'farofa', 'pao', 'biscoito', 'nhoque', 'seleta', 'cozid',
  'refogad', 'frit', 'saute', 'assad',
];

const HORTIFRUTI = ['Frutas e derivados', 'Verduras, hortaliças e derivados'];
/** Frutas e verduras comuns cadastradas à mão ou vindas de outras bases (sem categoria da TACO). */
const HORTIFRUTI_NOMES = [
  'banana', 'maca', 'laranja', 'tangerina', 'mexerica', 'mamao', 'manga', 'abacaxi', 'melancia', 'melao', 'uva', 'morango',
  'pera', 'goiaba', 'abacate', 'kiwi', 'limao', 'pessego', 'ameixa', 'alface', 'rucula', 'agriao', 'couve', 'espinafre',
  'repolho', 'brocolis', 'tomate', 'cenoura', 'beterraba', 'pepino', 'abobrinha', 'abobora', 'chuchu', 'pimentao', 'cebola',
  'berinjela', 'quiabo', 'vagem',
];

export const FOOD_TIPS: FoodTip[] = [
  {
    id: 'hortifruti-limpeza',
    kind: 'limpeza',
    title: 'Como higienizar',
    text:
      'Lave em água corrente na hora de comer, esfregando com as mãos (cascas firmes, como melão e pepino, com uma escovinha). Nas folhas, tire as de fora e lave uma a uma. Lave antes de descascar ou cortar, para a faca não levar a sujeira para dentro. Para comer cru, deixe de molho numa solução própria para alimentos (água sanitária sem perfume com indicação de uso em alimentos, ou produto específico para hortifrúti), na dose e no tempo do rótulo, e enxágue em água potável. Vinagre não serve para desinfetar: segundo a ANVISA, não tem eficácia comprovada e ainda muda o gosto.',
    sources: [ANVISA_HIGIENE, FDA_PRODUCE, UMN_PRODUCE],
    match: { first: HORTIFRUTI_NOMES, categories: HORTIFRUTI, none: PROCESSADOS },
  },
  {
    id: 'hortifruti-armazenamento',
    kind: 'armazenamento',
    title: 'Como guardar',
    text:
      'Guarde sem lavar e lave só na hora de comer: lavar antes de guardar deixa úmido e faz estragar mais rápido (a não ser que esteja muito sujo). Depois de cortado ou descascado, vai para a geladeira, abaixo de 5 °C, em pote fechado, e deve ser consumido em até 7 dias. Partes machucadas ou amassadas: corte fora antes de comer.',
    sources: [UMN_PRODUCE, FDA_PRODUCE],
    match: { first: HORTIFRUTI_NOMES, categories: HORTIFRUTI, none: PROCESSADOS },
  },
  {
    id: 'arroz-arsenio',
    kind: 'preparo',
    title: 'Arroz e arsênio: como reduzir no preparo',
    text:
      'Todo arroz absorve um pouco de arsênio do solo, e o integral tem mais porque ele fica no farelo. Não é motivo para cortar o arroz: o jeito de cozinhar tira boa parte. No método testado pela Universidade de Sheffield, você ferve o arroz por 5 minutos em água já fervendo, escorre, põe água nova e termina em fogo baixo até secar. Isso tirou mais de 50% do arsênio do integral e 74% do branco, sem perder os minerais. Variar os carboidratos ao longo da semana (feijão, batata, mandioca, aveia) também ajuda.',
    sources: [
      {
        name: 'Universidade de Sheffield: novo jeito de cozinhar arroz tira arsênio e mantém os minerais',
        url: 'https://www.sheffield.ac.uk/sustainable-food/news/new-way-cooking-rice-removes-arsenic-and-retains-mineral-nutrients-study-shows',
      },
      { name: 'Menon et al., 2021, Science of the Total Environment (PubMed 33153748)', url: 'https://pubmed.ncbi.nlm.nih.gov/33153748/' },
    ],
    match: { first: ['arroz'], none: ['carreteiro', 'bolinho', 'farinha', 'creme', 'doce', 'leite', 'biscoito', 'bebida'] },
  },
  {
    id: 'maca-casca',
    kind: 'preparo',
    title: 'Pode comer a casca',
    text:
      'A casca da maçã é segura e é onde ficam boa parte das fibras e dos antioxidantes (quercetina e outros polifenóis). A ideia de que ela "irrita o estômago" não vale para a maioria das pessoas. Se você tem gastrite, refluxo ou intestino sensível e sente desconforto, pode descascar: perde um pouco de fibra, mas nada além disso. Lave em água corrente esfregando com as mãos antes de comer ou descascar, para tirar sujeira e resíduos da superfície.',
    sources: [
      { name: 'Boyer e Liu, 2004, Nutrition Journal: os fitoquímicos da maçã e seus benefícios', url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC442131' },
      FDA_PRODUCE,
    ],
    match: { first: ['maca'], none: PROCESSADOS.concat(['peruana', 'vinagre']) },
  },
  {
    id: 'feijao-gases',
    kind: 'preparo',
    title: 'Feijão sem gases: molho de 8 horas',
    text:
      'Deixe o feijão de molho por pelo menos 8 horas antes de cozinhar: os açúcares que causam gases (rafinose e estaquiose) passam para a água e caem até pela metade. A Embrapa recomenda cozinhar na mesma água para não perder nutrientes, e jogar fora a água do molho e cozinhar em água limpa só se os gases ou o desconforto continuarem (trocar a água várias vezes durante o molho ajuda mais). Comer feijão com frequência, aos poucos, e mastigar bem também reduz os gases.',
    sources: [EMBRAPA_FEIJAO],
    match: { first: ['feijao'], none: ['broto', 'vagem', 'enlatad', 'farinha'] },
  },
  {
    id: 'feijao-cozimento',
    kind: 'atencao',
    title: 'Nunca cru ou mal cozido',
    text:
      'Feijão cru ou mal cozido tem lectinas (fito-hemaglutinina) que causam náusea, vômito e diarreia. O cozimento inativa as lectinas: cozinhe até ficar bem macio, na panela de pressão ou fervendo forte por pelo menos 10 minutos depois do molho. Panela elétrica de cozimento lento (slow cooker) não esquenta o bastante para isso. Feijão enlatado já vem cozido.',
    sources: [
      { name: 'Health Canada: lectinas em leguminosas secas', url: 'https://www.canada.ca/en/health-canada/services/food-nutrition/food-safety/chemical-contaminants/natural-toxins/lectins-legumes.html' },
      EMBRAPA_FEIJAO,
    ],
    match: { first: ['feijao'], none: ['broto', 'vagem', 'enlatad', 'farinha'] },
  },
  {
    id: 'batata-verde',
    kind: 'atencao',
    title: 'Batata verde ou brotada',
    text:
      'A batata produz glicoalcaloides (solanina), que deixam gosto amargo e, em quantidade, causam enjoo e dor de barriga. Eles aumentam com luz (a casca fica verde), brotos e batidas. Guarde em lugar escuro e fresco. Antes de cozinhar, tire bem as partes verdes e os brotos; descascar tira de 25 a 75% e cozinhar ou fritar tira mais. Se estiver muito verde ou amarga, prefira descartar.',
    sources: [
      { name: 'EFSA: glicoalcaloides em batatas, riscos avaliados (2020)', url: 'https://www.efsa.europa.eu/en/news/glycoalkaloids-potatoes-public-health-risks-assessed' },
      { name: 'EFSA, 2020: parecer científico sobre glicoalcaloides em alimentos', url: 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7417869' },
    ],
    match: { first: ['batata'], none: ['doce', 'baroa', 'chips', 'palha', 'nhoque', 'pure'] },
  },
  {
    id: 'mandioca-cozida',
    kind: 'atencao',
    title: 'Mandioca só cozida',
    text:
      'Mandioca (aipim, macaxeira) se come cozida, nunca crua: ao ser cortada ou ralada, a raiz pode liberar ácido cianídrico, que é tóxico. Descascar, tirar a entrecasca e cozinhar eliminam o problema. A mandioca-brava, com mais desses compostos, vai para farinha e polvilho, não para a panela de casa. Raiz que não amolece nem na pressão não deve ser usada. Para guardar: descascada e embalada na geladeira (o ideal é perto de 3 °C) por até 4 semanas, ou congelada por 4 a 6 meses.',
    sources: [
      {
        name: 'Embrapa Mandioca e Fruticultura: cartilha do aipim',
        url: 'https://www.infoteca.cnptia.embrapa.br/infoteca/bitstream/doc/1117995/1/CARTILHAAIPIMLucianaAINFO.pdf',
      },
    ],
    match: { first: ['mandioca', 'aipim', 'macaxeira'], none: ['farinha', 'fecula', 'polvilho', 'farofa', 'tapioca', 'chips'] },
  },
];
