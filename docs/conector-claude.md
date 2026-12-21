# Conector do HeavyFactor para o Claude

Igual ao conector do Hevy: depois de conectado, você conversa com o Claude sobre a sua dieta e os seus
treinos e ele lê e grava direto na sua conta do HeavyFactor.

O que o Claude consegue fazer:

| Ferramenta | O que faz |
| --- | --- |
| `get_overview` | Perfil, objetivo, metas do dia (kcal e macros), gasto adaptativo, o que já comeu hoje, média dos últimos 7 dias (e quantos dias bateu as metas), peso de tendência e variação na semana, último peso e último treino |
| `get_diary` | Refeições de um dia ou período, alimento por alimento |
| `get_nutrition_summary` | Médias de calorias, macros e micronutrientes, dias em que bateu a proteína |
| `get_weight_history` | Pesagens com o peso de tendência e a variação semanal |
| `get_workouts` | Treinos com séries, cargas, volume e séries por grupo muscular |
| `get_exercise_history` | Evolução de um exercício: melhor série, 1RM estimado, recordes |
| `get_routines`, `get_supplements` | Rotinas de treino e protocolo de suplementação |
| `search_foods`, `search_exercises` | Busca nos seus alimentos, na TACO e na base de alimentos do HeavyFactor (produtos do Brasil com código de barras), e na biblioteca de exercícios |
| `lookup_barcode` | Acha um produto pelo código de barras (seus alimentos, rótulos da comunidade e Open Food Facts) |
| `get_food_tips` | Dicas de limpeza, armazenamento e preparo do alimento, com fonte |
| `log_foods` | Registra uma refeição (e cadastra o alimento se ele não existir; alimento da base é copiado para a conta; fruta pode ser pesada com casca; peso pronto com `preparation`; receita em gramas prontos ou `servings`) |
| `get_food_preparations`, `set_cooking_factor` | Peso cru × pronto: preparos de um alimento (cru, cozido, airfryer/assado, grelhado/refogado) com o fator de rendimento, e o fator medido pelo usuário (pesou cru e pronto) |
| `delete_diary_entries` | Apaga lançamentos do diário |
| `log_weight` | Registra uma pesagem |
| `update_goals` | Muda objetivo, proteína por kg, atividade e outros parâmetros das metas |
| `save_routine`, `create_custom_exercise` | Cria ou edita rotinas e exercícios |
| `edit_workout` | Corrige treinos registrados: carga, repetições, tipo e RPE das séries, ou apaga séries e exercícios (ex.: erros de digitação que inflam recordes) |
| `update_food` | Corrige um alimento (nome, marca, valores por 100 g, porção); alimento da TACO vira cópia do usuário com o mesmo id, como no app. Avisa quando as kcal não batem com os macros |
| `create_food`, `delete_food`, `get_favorites`, `set_favorite` | Cadastra e apaga (ou arquiva) alimentos, e marca favoritos. Aceita vitaminas, minerais e ômegas (fósforo, selênio, B1–B12, folato, colina, EPA + DHA…) |
| `list_saved_meals`, `save_saved_meal`, `log_saved_meal`, `delete_saved_meal` | Pratos salvos (combos): cria, edita, registra no diário e apaga. No iPhone, lote de marmitas com peso pronto (`cooked_weight_g`) e porções (`servings`), registrado por porção ou gramas prontos |
| `get_shopping_list`, `generate_shopping_list`, `update_shopping_list`, `close_shopping_week`, `get_shopping_history`, `delete_shopping_week` | Lista de compras da semana: gera pelos pratos × vezes em peso cru, por seção do mercado; marca itens, anota preços, conclui a semana e mostra o histórico de preços |
| `list_recipes`, `save_recipe`, `delete_recipe` | Receitas em lote: ingredientes crus, peso final pronto (`cooked_weight_g`, editável depois) e porções (`servings`) (Android, web e desktop; no iPhone os pratos em lote fazem esse papel) |
| `update_diary_entry`, `copy_meal` | Corrige gramas, refeição, data ou alimento de um lançamento, e copia uma refeição para outro dia |
| `delete_weight`, `log_steps`, `set_training_day` | Apaga pesagem, registra passos (iPhone) e marca dia de treino |
| `update_profile`, `update_settings` | Nome, nascimento, altura, % de gordura, peso alvo, ritmo, programa de macros, dia do check-in; peso automático, gasto dinâmico, tema, o whey de reserva (`protein_top_up`: ligar, horário, qual whey e limite) e o limite diário de sódio (`sodium_limit_mg`) |
| `get_body_metrics`, `log_body_fat`, `log_measurements` | % de gordura, medidas, check-ins, histórico de objetivos e passos |
| `get_water`, `log_water` | Água do dia e meta (35 ml/kg, +500 ml em dia de treino; iPhone) |
| `save_supplement`, `delete_supplement`, `log_supplement` | Monta o protocolo de suplementos (com vitaminas e minerais por dose) e marca as doses tomadas |
| `get_sodium` | Sódio do dia ou de um período, como na tela Sódio: total em mg, sal equivalente, limite (padrão 2.000 mg), quanto ainda cabe, maiores fontes e alimentos sem o dado; `get_diary` e `get_overview` também trazem o sódio do dia |
| `get_protein_gap`, `log_protein_top_up`, `skip_protein_top_up` | Whey de reserva do fim do dia: quanto falta de proteína, a dose sugerida (meia dose = 15 g, até ~40 g de proteína) com o impacto nas calorias, registrar a dose na ceia e "Hoje não" |
| `log_workout`, `delete_workout`, `delete_routine` | Registra um treino feito, apaga treinos e rotinas |

Regra do projeto: toda função nova do app ganha a ferramenta correspondente aqui (veja o `CLAUDE.md`).

## Como funciona

```
Claude ──(MCP + OAuth)──▶ Supabase Edge Function "mcp" ──▶ tabela user_state (o mesmo JSON que o app sincroniza)
   │                                                              ▲
   └─ login: Supabase Auth (OAuth 2.1) ─▶ página de autorização   │ o app envia e busca as mudanças
                                          no GitHub Pages          │
                                                         app Android / web / desktop / iPhone
```

- **Servidor**: `supabase/functions/mcp`. Usa a mesma lógica do app (metas, gasto adaptativo, busca de
  alimentos, recordes), empacotada em `domain.generated.js` por `npm run mcp:build`. Rode de novo esse
  comando sempre que mudar algo em `src/domain` ou `src/data`, e publique a função.
- **Login**: o próprio Supabase Auth faz o papel de servidor OAuth. O Claude se registra sozinho
  (registro dinâmico de cliente) e manda você para a página `pages/oauth/consent.html`, onde você entra
  com o código do e-mail (mesma conta do app) e clica em Permitir.
- **Segurança**: o token que o Claude recebe é da sua conta; o servidor lê e grava `user_state` com esse
  token, então a RLS garante que ele só vê os seus dados. Você pode desconectar quando quiser na mesma
  página (`https://githyot.github.io/MacroFactorBR/oauth/consent`) ou removendo o conector no Claude.
- **Gravações**: o Claude altera o estado na nuvem e marca `updatedAt`. O app busca a versão nova ao
  abrir e ao voltar para a tela. Se você mexer no app sem internet ao mesmo tempo, vale a versão mais
  nova, como na sincronização normal.

## Configuração (uma vez)

### 1. Supabase

Crie o projeto em supabase.com (região São Paulo). O banco e as funções são
publicados pela ação **Supabase** do GitHub (`.github/workflows/supabase-deploy.yml`), sem instalar nada:

1. Em supabase.com › Account › Access Tokens, gere um token.
2. No repositório, em Settings › Secrets and variables › Actions:
   - Secrets: `SUPABASE_ACCESS_TOKEN` (o token). Opcional: `ANTHROPIC_API_KEY` para a IA do app.
     A senha do banco não é necessária: as migrations sobem pela API de gerenciamento.
   - Variables: `SUPABASE_PROJECT_REF` (o `xxxx` de `https://xxxx.supabase.co`).
3. Actions › Supabase › Run workflow. Ela roda de novo sozinha a cada mudança em `supabase/` na main.

No template de e-mail "Magic Link" (Authentication › Emails), inclua `{{ .Token }}` para o e-mail trazer o
código de 6 dígitos.

No painel do Supabase:

1. **Authentication › OAuth Server**: ligue o servidor OAuth 2.1, coloque `/oauth/consent` em
   *Authorization path* e ligue *Dynamic client registration*.
2. **Authentication › URL Configuration**: em *Site URL* coloque `https://githyot.github.io/MacroFactorBR`.
   Em *Redirect URLs* mantenha `heavyfactor://**` (o app usa código por e-mail, então nada muda para ele).
3. **Project Settings › JWT Keys**: se o projeto ainda usa a chave antiga (HS256), migre para chaves
   assimétricas (ES256 ou RS256), como o Supabase recomenda para o servidor OAuth.

### 2. GitHub Pages (página de autorização)

1. No repositório: **Settings › Pages › Source = GitHub Actions**.
2. **Settings › Secrets and variables › Actions › Variables**: crie `SUPABASE_URL`
   (`https://<ref>.supabase.co`) e `SUPABASE_ANON_KEY` (a mesma chave `anon` do `.env`).
3. **Actions › Página do conector › Run workflow**. A página fica em
   `https://githyot.github.io/MacroFactorBR/oauth/consent`.

### 3. App

- **Android, web e desktop**: entre na sua conta (Perfil › Conta e dados) para os dados subirem para a
  nuvem. A mesma tela mostra o endereço do conector.
- **iPhone (app Swift)**: em Perfil › Claude, cole o endereço do projeto (`https://<ref>.supabase.co`) e a
  chave `anon` (Project Settings › API), digite o e-mail, toque em "Receber código por e-mail", digite o
  código e toque em "Entrar e ligar o conector". O backup no iCloud continua igual; o app envia uma cópia
  5 s depois de cada mudança e busca o que o Claude gravou ao abrir ou voltar para o app. "Desligar o
  conector" pode apagar a cópia da nuvem.

Use um app só por conta (ou o Expo ou o de iPhone): o app Expo substitui a cópia inteira no formato dele.

### 4. Claude

**Configurações › Conectores › Adicionar conector personalizado**:

- Nome: `HeavyFactor`
- URL: `https://<ref>.supabase.co/functions/v1/mcp`

Clique em **Conectar**, entre com o código do e-mail e permita. Depois é só pedir, por exemplo:
"como está minha proteína nas últimas 2 semanas?", "registra no almoço 150 g de arroz e 200 g de frango",
"monta um PPL de 6 dias e salva as rotinas".

## Testes

```bash
npm run mcp:test   # testes do servidor (Deno)
```

**Micronutrientes e iPhone antigo.** O app de iPhone anterior aos micronutrientes novos recusa uma chave
de nutriente que não conhece. O app novo envia `nutrientFormat: 2`; sem essa marca, o conector grava
nos estados do iPhone só as chaves antigas (`LEGACY_SWIFT_NUTRIENT_KEYS` em `src/domain/nutrients.ts`).
