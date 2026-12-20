# HeavyFactor

App de dieta brasileiro para musculação e ganho de massa magra. Calcula metas de calorias, proteína, carboidratos e gorduras, acompanha micronutrientes e cadastra alimentos pelo código de barras, pela foto da tabela nutricional, por texto, por voz ou pela foto do prato.

> Antes se chamava MacroFactorBR. Os dados salvos no aparelho continuam valendo depois da troca de nome no desktop e na web.

Roda em **Android, iOS e web** a partir de um único código (TypeScript + Expo/React Native).

## O que o app faz

**Metas e progresso**
- Perfil com sexo, idade, altura, peso, % de gordura, atividade, objetivo, nível de treino e dias de treino.
- Proteína em primeiro lugar: meta em g/kg (padrão 2,0), meta por refeição, leucina por refeição (≥ 2,5 g) e qualidade da proteína (DIAAS).
- Superávit pelo nível de treino (iniciante 1–1,5 %/mês, intermediário 0,5–1 %, avançado 0,25–0,5 %), explicado número a número.
- Gasto adaptativo pela tendência do peso: a meta se recalcula sozinha pelo gasto real. O check-in semanal mostra o ritmo contra o alvo e avisa bulking sujo.
- Ciclo de carboidrato opcional (dia de treino × descanso, mesma média semanal).
- Medidas corporais (cintura, quadril, peito, ombros, pescoço, braços e coxas dos dois lados, antebraço, panturrilha, % de gordura), fotos de progresso (ficam só no aparelho) e gráfico de tendência.

**Registro de alimentos**
- Base TACO completa (597 alimentos) + suplementos e pratos típicos, com busca por sinônimos regionais (aipim/macaxeira/mandioca).
- Medidas caseiras (concha, escumadeira, colher, unidade, scoop) e conversão cru ↔ cozido pelo rendimento.
- Código de barras: procura nos seus alimentos, na base da comunidade e na Open Food Facts; se não achar, foto da tabela (OCR) com leitura do formato novo (RDC 429) e antigo (RDC 360). Foto da frente sugere nome e lê os selos "ALTO EM".
- Texto livre e voz ("2 ovos, 150 g de arroz cozido e 1 concha de feijão"), interpretado no aparelho, com a IA como reserva.
- Foto do prato com IA (3 por dia no grátis).
- Receitas e marmitas pelo peso pronto, com código para compartilhar.
- Favoritos, recentes, refeições salvas, copiar refeição de ontem.
- Custo por 30 g de proteína para comparar marcas.

**Suplementação**
- Origem da proteína: quanto vem da comida e quanto de pó (whey, albumina, caseína, proteína vegetal, hipercalórico), no dia e na média da semana.
- Protocolo de suplementos, vitaminas e minerais e medicamentos, com dose, unidade, vezes ao dia, horários e dias da semana. As doses são marcadas na tela Hoje e a adesão aparece em 7 dias.
- Modelos prontos: creatina, cafeína, multivitamínico, vitamina D3, ômega 3, B12, magnésio, zinco, vitamina C, cálcio e ferro, cada um com uma explicação curta.
- Vitaminas e minerais tomados entram no painel de micronutrientes, com aviso quando a soma passa do limite seguro (UL).
- Medicamentos só são registrados e lembrados: o app não sugere doses.

**Treino (no estilo Hevy)**
- Biblioteca com mais de 280 exercícios em português (máquinas articuladas e de placa, polias, Smith, barra W, elástico, kettlebell, TRX e funcional), filtro por músculo e por equipamento, e exercícios personalizados.
- Programas prontos para hipertrofia: Full body 3x, Superior/Inferior 4x, Push/Pull/Legs 6x, ABC, Só máquinas 4x e Glúteos e pernas 4x.
- Rotinas editáveis (séries, faixa de repetições, descanso) organizadas em pastas.
- Treino ao vivo: coluna "Anterior", séries de aquecimento, falha e drop, RPE opcional, timer de descanso com vibração.
- Progressão dupla automática (sugere quando subir carga), recordes (carga, 1RM estimado, volume, melhor carga por repetição) e gráfico de evolução.
- Séries semanais por músculo comparadas com a faixa de 10–20, sequência semanal e calculadora de anilhas.
- Ligado à dieta: terminar o treino marca o dia de treino (ciclo de carboidrato) e lembra da proteína pós-treino.

**Aparência**
- 7 temas em Perfil › Aparência: Padrão, Pixel (Material You), One UI, iOS 26 (vidro líquido), Windows 11 (Fluent), macOS e GNOME (Adwaita).
- Cada tema tem modo claro e escuro, e o modo Automático segue o aparelho.
- Os temas reproduzem cores, cantos, espaçamento e efeitos de cada sistema, sem logos nem fontes proprietárias. O vidro do iOS 26 e do macOS usa desfoque real na web; no celular os cartões ficam translúcidos.

**Planejamento e dados**
- Cardápio automático da semana com comida brasileira e lista de compras em quantidades cruas.
- Painel de micronutrientes com alvos por sexo e idade (DRIs) e sugestões de alimentos. Nutrientes sem dado suficiente nos alimentos do dia (a TACO não traz vitamina D nem B12) aparecem como "sem dados" em vez de 0%.
- Exportação em PDF e CSV para o nutricionista.
- Conta por e-mail (código, sem senha), sincronização entre aparelhos, Health Connect e Apple Saúde.
- LGPD: consentimento, exportar tudo e excluir conta.
- Plano Pro (R$ 14,90/mês ou R$ 99/ano) por RevenueCat. Enquanto `EXPO_PUBLIC_PAYWALL_ENABLED` não for `true`, tudo fica liberado.

## Instalando

Cada [release](https://github.com/Githyot/MacroFactorBR/releases) traz os instaladores, gerados pelo GitHub Actions (fluxo "Instaladores"):

| Sistema | Arquivo | Como instalar |
| --- | --- | --- |
| Android | `HeavyFactor-<versão>-android.apk` | Abra o arquivo no celular e permita instalar de fontes desconhecidas. |
| Fedora, openSUSE, RHEL | `HeavyFactor-<versão>-x86_64.rpm` | `sudo dnf install ./HeavyFactor-*.rpm` |
| Ubuntu, Debian, Mint | `HeavyFactor-<versão>-amd64.deb` | `sudo apt install ./HeavyFactor-*.deb` |
| Qualquer Linux | `HeavyFactor-<versão>-x86_64.AppImage` | `chmod +x HeavyFactor-*.AppImage` e abra. |
| Web | `HeavyFactor-<versão>-web.zip` | Publique a pasta em qualquer hospedagem de sites estáticos. |

O app de Linux é a versão web numa janela própria (Electron, pasta `desktop/`). Código de barras pela câmera e Health Connect/Apple Saúde só existem no celular, e o ditado por voz não funciona no app de desktop.

O APK é assinado com a chave de desenvolvimento: serve para instalar direto, mas para a Play Store é preciso gerar com a sua chave (EAS ou keystore própria).

## Rodando

```bash
npm install
npm run web        # navegador
npm start          # Expo Go no celular (sem OCR, Saúde e pagamentos)
npm test           # testes da lógica
npm run typecheck
```

Sem `.env` o app funciona 100% offline. OCR nativo (ML Kit), Health Connect, Apple Saúde e RevenueCat são módulos nativos e **não rodam no Expo Go**: gere um development build.

```bash
npx expo run:android   # ou run:ios num Mac
# ou na nuvem: npx eas-cli@latest build --profile development
```

Na web, o OCR usa Tesseract.js e a voz usa o reconhecimento de fala do navegador (Chrome/Edge).

## Configurando o servidor (Supabase)

1. Crie um projeto em supabase.com e copie a URL e a chave `anon` para `.env` (veja `.env.example`).
2. Aplique o banco e publique as funções com a [CLI do Supabase](https://supabase.com/docs/guides/cli):
   ```bash
   npx supabase link --project-ref <seu-projeto>
   npx supabase db push
   npx supabase secrets set ANTHROPIC_API_KEY=<sua-chave>
   npx supabase functions deploy ai
   npx supabase functions deploy delete-account
   npx supabase functions deploy mcp
   ```
3. Em Authentication › Providers, deixe o login por e-mail ativo. No template "Magic Link", inclua `{{ .Token }}` para o e-mail trazer o código de 6 dígitos.

A base de alimentos do HeavyFactor (tabela `food_catalog`) junta a TACO, os produtos vendidos no Brasil do Open Food Facts (limpos: kcal que fecham com os macros, um produto por código de barras) e rótulos conferidos à mão em `scripts/foods/heavyfactor.csv`. A ação "Base de alimentos" monta e grava a base (`scripts/foods/build_catalog.py` e `load_catalog.py`); ela roda sozinha depois da atualização mensal do Open Food Facts. Bases que proíbem guardar os dados (como a do FatSecret) não entram.

O banco tem as tabelas do estado do usuário (sincronização), da base compartilhada de alimentos (um produto vira "conferido" com 2 confirmações), dos relatórios de erro e do uso da IA, todas com RLS. A função `ai` usa o Claude e nunca expõe a chave no app. Cada ação tem limite diário (grátis/Pro): foto 3/60, tabela 30/200, texto 40/300, coach 5/30.

## Conector para o Claude

O HeavyFactor tem um conector (servidor MCP) para o Claude ler e gravar diário, metas, pesagens e treinos, como o do Hevy. Configuração e lista de ferramentas em [docs/conector-claude.md](docs/conector-claude.md).

## Pagamentos (RevenueCat)

Crie os produtos mensal e anual nas lojas, um entitlement `pro` e uma offering padrão no RevenueCat. Coloque as chaves públicas em `.env` e ligue `EXPO_PUBLIC_PAYWALL_ENABLED=true` quando quiser cobrar.

## Estrutura

```
src/
  app/            telas (Expo Router)
  components/     componentes visuais e temas (themes.ts, ui.tsx)
  domain/         lógica pura e testada: metas, check-in, TDEE adaptativo, leitor de tabela, receitas,
                  medidas, cru/cozido, micros, cardápio, relatórios, treino (domain/workout)
  data/           TACO completa (gerada por scripts/import-taco.mjs) e suplementos
  services/       Supabase, sincronização, IA, OCR, Saúde, pagamentos, arquivos, voz
  store/          estado salvo no aparelho (zustand + AsyncStorage)
supabase/         banco (migrations) e funções (ai, delete-account)
```

## Contribuindo

Issues e pull requests são bem-vindos. Antes de abrir um PR, rode `npm test`, `npm run typecheck` e `npm run lint`.

Nunca coloque chaves no código: as variáveis ficam no `.env` (fora do git, veja `.env.example`) e a chave da Anthropic fica só nos secrets do Supabase. Instaladores (APK, RPM, DEB, AppImage, EXE) vão anexados às releases, não ao repositório.

## Aviso

O app é uma ferramenta de acompanhamento e não substitui nutricionista, médico ou educador físico. As metas são estimativas a partir de fórmulas publicadas; ajuste com um profissional, principalmente se você tem alguma condição de saúde. O app registra medicamentos, mas nunca sugere doses.

Este é um projeto independente, sem vínculo com MacroFactor, Hevy ou qualquer outro app citado. Os nomes aparecem só como referência de estilo e pertencem aos seus donos.

## Créditos

- Tabela Brasileira de Composição de Alimentos (TACO), 4ª edição, NEPA/UNICAMP. Dados em CSV via [raulfdm/taco-api](https://github.com/raulfdm/taco-api) (MIT).
- Produtos industrializados via [Open Food Facts](https://world.openfoodfacts.org) (ODbL).
- Produtos vendidos no Brasil da [Open Food Facts](https://world.openfoodfacts.org) (© colaboradores da Open Food Facts, [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/)), recortados por `scripts/off/build_br.py` e levados dentro do app iPhone para busca e código de barras sem internet (`apple/HeavyFactorCore/Sources/HeavyFactorCore/Resources/off-br.tsv.gz`). Para atualizar: rodar o fluxo "Base Open Food Facts (Brasil)" e copiar o arquivo da branch `off-data`.
- Base de alimentos do HeavyFactor (`food_catalog` no Supabase): derivada da TACO e da Open Food Facts; a parte que vem da Open Food Facts segue sob a [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
- Fração comestível das frutas pesadas com casca: FAO, Food Composition Table for Use in East Asia; maçã e abacaxi: USDA ERS.
- Dicas de limpeza, armazenamento e preparo (`src/data/foodTips.ts`): ANVISA, Embrapa, FDA, EFSA, Health Canada, University of Minnesota Extension e estudos citados em cada dica.
- Imagens dos exercícios do [Free Exercise DB](https://github.com/yuhonas/free-exercise-db) (domínio público, Unlicense), carregadas direto do repositório original.

## Licença

Código sob a [licença MIT](LICENSE). Os dados de terceiros acima seguem as licenças de cada fonte.
